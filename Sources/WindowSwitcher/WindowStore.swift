import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Tracks live windows across running regular apps and maintains Most-Recently-Used (MRU) order.
@MainActor
final class WindowStore {
    private var mruOrder: [WindowKey] = []
    private var observers: [pid_t: AXObserver] = [:]
    private var workspaceObservers: [NSObjectProtocol] = []
    private let selfPID = ProcessInfo.processInfo.processIdentifier

    init() {}

    deinit {
        for token in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    func startTracking() {
        guard workspaceObservers.isEmpty else { return }

        let nc = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                Task { @MainActor [weak self] in
                    self?.handleAppActivated(app)
                }
            }
        )
        workspaceObservers.append(
            nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                Task { @MainActor [weak self] in
                    if app.activationPolicy == .regular {
                        self?.attachObserver(for: app.processIdentifier)
                    }
                }
            }
        )
        workspaceObservers.append(
            nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                Task { @MainActor [weak self] in
                    self?.handleAppTerminated(pid: app.processIdentifier)
                }
            }
        )

        refreshObserversIfNeeded()
        // Seed initial MRU with frontmost app's focused window
        if let frontApp = NSWorkspace.shared.frontmostApplication {
            handleAppActivated(frontApp)
        }
    }

    func refreshObserversIfNeeded() {
        guard AXIsProcessTrusted() else { return }
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            let pid = app.processIdentifier
            if pid != selfPID, observers[pid] == nil {
                attachObserver(for: pid)
            }
        }
    }

    /// Queries current-Space and minimized windows from all regular running apps, ordered by MRU.
    /// Marks hidden-app and full-screen state truthfully; unknown state stays false rather than guessed.
    func fetchWindows(
        includeMinimized: Bool,
        ignoredBundleIdentifiers: [String] = [],
        scope: DisplayScope = .allDisplays,
        includeWindowlessApps: Bool = false
    ) -> [WindowItem] {
        guard AXIsProcessTrusted() else { return [] }
        refreshObserversIfNeeded()

        let ignoredSet = Set(ignoredBundleIdentifiers)
        let regularApps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular
                && $0.processIdentifier != selfPID
                && !$0.isTerminated
                && !($0.bundleIdentifier.map { ignoredSet.contains($0) } ?? false)
        }

        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var collected: [WindowItem] = []
        var appsWithWindows: Set<pid_t> = []

        for app in regularApps {
            let pid = app.processIdentifier
            let appEl = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(appEl, 0.08)

            var windowsValue: CFTypeRef?
            let err = AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &windowsValue)
            guard err == .success, let axWindows = windowsValue as? [AXUIElement] else {
                continue
            }

            let appName = app.localizedName ?? app.bundleIdentifier ?? "App"
            let appIcon = app.icon
            let bundleID = app.bundleIdentifier
            let launchDate = app.launchDate
            let appIsHidden = app.isHidden

            for axWin in axWindows {
                guard isEligibleWindow(axWin) else { continue }

                let isMinimized = copyBoolAttribute(axWin, kAXMinimizedAttribute) ?? false
                if !includeMinimized && isMinimized {
                    continue
                }

                let rawTitle = copyStringAttribute(axWin, kAXTitleAttribute) ?? ""
                let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? appName : rawTitle

                let windowID = PrivateAXBridge.windowID(for: axWin) ?? CGWindowID(truncatingIfNeeded: CFHash(axWin))
                let key = WindowKey(pid: pid, windowID: windowID)
                let frame = windowFrame(axWin)
                let displayID = displayID(forAXRect: frame)

                collected.append(
                    WindowItem(
                        key: key,
                        pid: pid,
                        appName: appName,
                        bundleIdentifier: bundleID,
                        launchDate: launchDate,
                        appIcon: appIcon,
                        title: title,
                        windowID: windowID,
                        displayID: displayID,
                        isMinimized: isMinimized,
                        isHidden: appIsHidden,
                        isFullScreen: isWindowFullScreen(axWin),
                        mruRank: Int.max,
                        axElement: axWin
                    )
                )
                appsWithWindows.insert(pid)
            }
        }

        // A08: distinct application-level entries for eligible apps without discoverable windows.
        if includeWindowlessApps {
            let candidates = regularApps
                .filter { !appsWithWindows.contains($0.processIdentifier) }
                .map {
                    SwitcherCoverage.WindowlessAppCandidate(
                        pid: $0.processIdentifier,
                        appName: $0.localizedName ?? $0.bundleIdentifier ?? "App",
                        bundleIdentifier: $0.bundleIdentifier,
                        launchDate: $0.launchDate,
                        appIcon: $0.icon
                    )
                }
            collected.append(contentsOf: SwitcherCoverage.appOnlyEntries(
                apps: candidates,
                windows: collected,
                ignoredBundleIdentifiers: ignoredBundleIdentifiers
            ))
        }

        // Ensure frontmost app's focused window is at MRU index 0 if known
        if let frontPID, let frontKey = focusedWindowKey(for: frontPID) {
            promoteToMRUFront(frontKey)
        }

        // Prune MRU keys that no longer exist
        let activeKeys = Set(collected.map(\.key))
        mruOrder.removeAll { !activeKeys.contains($0) }

        // Append any newly discovered windows not yet in mruOrder
        for item in collected where !mruOrder.contains(item.key) {
            mruOrder.append(item.key)
        }

        var rankLookup: [WindowKey: Int] = [:]
        for (idx, key) in mruOrder.enumerated() {
            rankLookup[key] = idx
        }

        for idx in collected.indices {
            collected[idx].mruRank = rankLookup[collected[idx].key] ?? Int.max
        }

        let activeDID = scope == .activeDisplay ? activeDisplayID() : nil
        let filtered = WindowFilter.filter(
            collected,
            ignoredBundleIdentifiers: ignoredBundleIdentifiers,
            scope: scope,
            activeDisplayID: activeDID
        )

        return filtered.sorted { $0.mruRank < $1.mruRank }
    }

    func activeDisplayID() -> CGDirectDisplayID {
        if let screen = activeDisplayScreen(),
           let did = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
            return did
        }
        return CGMainDisplayID()
    }

    /// Promotes a focused window to the front of the MRU list (called on focus or after switching).
    func recordFocus(for key: WindowKey) {
        promoteToMRUFront(key)
    }

    /// Resolves the active display: display of the currently focused window, falling back to mouse cursor display.
    func activeDisplayScreen() -> NSScreen? {
        if AXIsProcessTrusted(), let frontApp = NSWorkspace.shared.frontmostApplication {
            let appEl = AXUIElementCreateApplication(frontApp.processIdentifier)
            AXUIElementSetMessagingTimeout(appEl, 0.05)
            var focusedRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
               let focusedWin = focusedRef {
                let winEl = focusedWin as! AXUIElement
                if let rect = windowFrame(winEl) {
                    let did = displayID(forAXRect: rect)
                    if let screen = screen(for: did) {
                        return screen
                    }
                }
            }
        }

        return pointerDisplayScreen()
    }

    /// Display currently containing the mouse cursor (B07 pointer placement).
    func pointerDisplayScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        if let mouseScreen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            return mouseScreen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    /// Display with the menu bar (B07 primary placement).
    func primaryDisplayScreen() -> NSScreen? {
        NSScreen.screens.first ?? NSScreen.main
    }

    // MARK: - Private MRU & AXObserver

    private func handleAppActivated(_ app: NSRunningApplication) {
        guard app.activationPolicy == .regular, app.processIdentifier != selfPID else { return }
        attachObserver(for: app.processIdentifier)
        if let key = focusedWindowKey(for: app.processIdentifier) {
            promoteToMRUFront(key)
        } else {
            // Promote most recent existing window of this app if focused window isn't exposed yet
            if let existing = mruOrder.first(where: { $0.pid == app.processIdentifier }) {
                promoteToMRUFront(existing)
            }
        }
    }

    private func handleAppTerminated(pid: pid_t) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        mruOrder.removeAll { $0.pid == pid }
    }

    private func attachObserver(for pid: pid_t) {
        guard AXIsProcessTrusted(), observers[pid] == nil, pid != selfPID else { return }

        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, refcon in
            guard let refcon else { return }
            let store = Unmanaged<WindowStore>.fromOpaque(refcon).takeUnretainedValue()
            let notifName = notification as String
            if notifName == kAXFocusedWindowChangedNotification {
                var pid: pid_t = 0
                AXUIElementGetPid(element, &pid)
                let wid = PrivateAXBridge.windowID(for: element) ?? CGWindowID(truncatingIfNeeded: CFHash(element))
                let key = WindowKey(pid: pid, windowID: wid)
                Task { @MainActor in
                    store.promoteToMRUFront(key)
                }
            }
        }

        let err = AXObserverCreate(pid, callback, &observer)
        guard err == .success, let observer else { return }

        let appEl = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(observer, appEl, kAXFocusedWindowChangedNotification as CFString, refcon)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    private func promoteToMRUFront(_ key: WindowKey) {
        mruOrder.removeAll { $0 == key }
        mruOrder.insert(key, at: 0)
    }

    private func focusedWindowKey(for pid: pid_t) -> WindowKey? {
        guard AXIsProcessTrusted() else { return nil }
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 0.05)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
              let focusedWin = focusedRef else {
            return nil
        }
        let winEl = focusedWin as! AXUIElement
        let wid = PrivateAXBridge.windowID(for: winEl) ?? CGWindowID(truncatingIfNeeded: CFHash(winEl))
        return WindowKey(pid: pid, windowID: wid)
    }

    // MARK: - AX Attribute Helpers

    private func isEligibleWindow(_ element: AXUIElement) -> Bool {
        if let role = copyStringAttribute(element, kAXRoleAttribute), role != kAXWindowRole {
            return false
        }
        if let subrole = copyStringAttribute(element, kAXSubroleAttribute) {
            let allowed: Set<String> = [kAXStandardWindowSubrole, kAXDialogSubrole]
            if !allowed.contains(subrole) {
                return false
            }
        }
        let isMinimized = copyBoolAttribute(element, kAXMinimizedAttribute) ?? false
        if !isMinimized, let rect = windowFrame(element) {
            if rect.width < 40 || rect.height < 40 {
                return false
            }
        }
        return true
    }

    /// Full-screen state via the standard AX window attribute; unknown stays false (A07/B06 truthfulness).
    private func isWindowFullScreen(_ element: AXUIElement) -> Bool {
        copyBoolAttribute(element, "AXFullScreen") ?? false
    }

    private func copyStringAttribute(_ element: AXUIElement, _ attr: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private func copyBoolAttribute(_ element: AXUIElement, _ attr: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &value) == .success else {
            return nil
        }
        return (value as? NSNumber)?.boolValue
    }

    private func windowFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef, let sizeVal = sizeRef else {
            return nil
        }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posVal as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: point, size: size)
    }

    private func displayID(forAXRect rect: CGRect?) -> CGDirectDisplayID {
        guard let rect, !rect.isEmpty else {
            return CGMainDisplayID()
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        let err = CGGetDisplaysWithRect(rect, 8, &displays, &count)
        if err == .success, count > 0 {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            for idx in 0..<Int(count) {
                let did = displays[idx]
                if CGDisplayBounds(did).contains(center) {
                    return did
                }
            }
            return displays[0]
        }
        return CGMainDisplayID()
    }

    private func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return NSScreen.screens.first { screen in
            (screen.deviceDescription[key] as? CGDirectDisplayID) == displayID
        }
    }
}
