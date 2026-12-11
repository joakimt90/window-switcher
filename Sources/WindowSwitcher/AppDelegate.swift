import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import Foundation

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var permissionMenuItem: NSMenuItem!
    private var grantPermissionMenuItem: NSMenuItem!
    private var secureInputMenuItem: NSMenuItem!
    private var wakeObserver: NSObjectProtocol?

    private let settingsStore = SettingsStore()
    private let windowStore = WindowStore()
    private let hotkeyManager = HotkeyManager()
    private let gestureManager = TrackpadGestureManager()
    private let thumbnailCapture = ThumbnailCapture()
    private let viewModel = SwitcherViewModel()
    private lazy var panelController = SwitcherPanelController(
        viewModel: viewModel,
        onCommit: { [weak self] item in
            self?.commitSelection(item)
        },
        onWindowAction: { [weak self] action, item in
            self?.performWindowAction(action, on: item)
        },
        onOutsideClick: { [weak self] in
            self?.cancelSwitcher()
        }
    )
    private let permissionsController = PermissionsWindowController()
    private lazy var settingsWindowController = SettingsWindowController(
        settingsStore: settingsStore,
        onRecordingChanged: { [weak self] isRecording in
            self?.hotkeyManager.isRecordingShortcut = isRecording
        }
    )

    private var cancellables: Set<AnyCancellable> = []
    private var permissionPollTimer: Timer?
    /// Profile driving the visible session; governs release behaviour overrides (C02).
    private var activeProfile: TriggerProfile?
    private var sessionFrontmostPID: pid_t?
    private var sessionActiveDisplayID: CGDirectDisplayID?
    private var activeSessionID: UUID?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupMainMenu()
        setupMenuBar()
        wireCallbacks()
        observeSettings()
        observeSystemWake()

        hotkeyManager.updateBindings(settingsStore.settings.activeKeyboardBindings)
        hotkeyManager.searchEnabled = settingsStore.settings.searchEnabled
        hotkeyManager.sessionActionKeys = settingsStore.settings.sessionActionKeys

        permissionsController.onPermissionGranted = { [weak self] in
            self?.activatePrivilegedSubsystems()
        }

        if AXIsProcessTrusted() {
            activatePrivilegedSubsystems()
        } else {
            updatePermissionUI(granted: false)
            permissionsController.show()
            startBackgroundPermissionCheck()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        hotkeyManager.stop()
        gestureManager.stop()
        thumbnailCapture.stop()
        permissionPollTimer?.invalidate()
    }

    // MARK: - Setup

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit WindowSwitcher", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "WindowSwitcher")
        }

        let menu = NSMenu()
        menu.delegate = self
        let permissionName = WindowControlPermission.settingsPaneName()
        permissionMenuItem = NSMenuItem(title: "\(permissionName): Checking…", action: nil, keyEquivalent: "")
        permissionMenuItem.isEnabled = false
        menu.addItem(permissionMenuItem)

        grantPermissionMenuItem = NSMenuItem(title: "Set Up Window Control…", action: #selector(openPermissionsOnboarding), keyEquivalent: "")
        grantPermissionMenuItem.target = self
        menu.addItem(grantPermissionMenuItem)

        // WS-015: hidden unless another app holds macOS Secure Event Input
        secureInputMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        secureInputMenuItem.isEnabled = false
        secureInputMenuItem.isHidden = true
        menu.addItem(secureInputMenuItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit WindowSwitcher", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func wireCallbacks() {
        gestureManager.onSwipe = { [weak self] direction in
            self?.handleGestureTrigger(backward: direction == .down)
        }
        hotkeyManager.onActivateOrCycle = { [weak self] backward, combo in
            self?.handleKeyboardTrigger(combo: combo, backward: backward)
        }
        hotkeyManager.onNavigate = { [weak self] direction in
            self?.viewModel.navigate(direction)
        }
        hotkeyManager.onModifiersReleased = { [weak self] in
            guard let self else { return }
            let behavior = self.activeProfile?.releaseBehaviorOverride
                ?? self.settingsStore.settings.modifierReleaseBehavior
            if behavior == .switchToSelected {
                self.commitCurrentSelection()
            }
        }
        hotkeyManager.onConfirm = { [weak self] in
            self?.commitCurrentSelection()
        }
        hotkeyManager.onCancel = { [weak self] in
            guard let self else { return }
            // D06 rule: Escape clears an active search first, otherwise cancels.
            if !self.viewModel.searchQuery.isEmpty {
                self.viewModel.setSearchQuery("")
            } else {
                self.cancelSwitcher()
            }
        }
        hotkeyManager.onSearchInput = { [weak self] change in
            guard let self else { return }
            if let change {
                self.viewModel.setSearchQuery(self.viewModel.searchQuery + change)
            } else if !self.viewModel.searchQuery.isEmpty {
                self.viewModel.setSearchQuery(String(self.viewModel.searchQuery.dropLast()))
            }
        }
        hotkeyManager.onWindowAction = { [weak self] action in
            guard let self, let item = self.viewModel.selectedWindow else { return }
            self.performWindowAction(action, on: item)
        }
        hotkeyManager.isTriggerSuppressed = { [weak self] in
            guard let self else { return false }
            let exceptions = self.settingsStore.settings.foregroundTriggerExceptions
            guard !exceptions.isEmpty else { return false }
            return NSWorkspace.shared.frontmostApplication?.bundleIdentifier.map { exceptions.contains($0) } ?? false
        }
    }

    private func observeSettings() {
        viewModel.$searchQuery
            .sink { [weak self] query in
                self?.hotkeyManager.hasActiveSearchQuery = !query.trimmingCharacters(in: .whitespaces).isEmpty
            }
            .store(in: &cancellables)

        viewModel.$selectedKey
            .dropFirst()
            .sink { [weak self] key in
                guard let self, let key, self.panelController.isVisible,
                      self.viewModel.presentationMode == .thumbnails else { return }
                self.thumbnailCapture.requestPreview(for: key)
            }
            .store(in: &cancellables)

        settingsStore.$settings
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newSettings in
                guard let self else { return }
                self.hotkeyManager.updateBindings(newSettings.activeKeyboardBindings)
                self.hotkeyManager.searchEnabled = newSettings.searchEnabled
                self.hotkeyManager.sessionActionKeys = newSettings.sessionActionKeys
                self.updateGestureCapture(for: newSettings)
                self.viewModel.applySettings(newSettings)
                let currentScreen = self.windowStore.activeDisplayScreen()
                let availableWidth = max(260, (currentScreen?.visibleFrame.width ?? 1200) - SwitcherLayoutGeometry.screenMargin * 2)
                self.viewModel.updateLayoutBounds(maxPanelWidth: availableWidth)
                if self.panelController.isVisible {
                    let windows = self.windowStore.fetchWindows(
                        includeMinimized: newSettings.showMinimized,
                        ignoredBundleIdentifiers: newSettings.ignoredBundleIdentifiers,
                        scope: newSettings.displayScope
                    )
                    self.viewModel.windows = windows
                    self.viewModel.sanitizeSelection()
                    self.panelController.relayoutIfVisible(
                        on: self.sessionScreen(),
                        appearance: newSettings.appearance,
                        background: newSettings.panelBackground
                    )
                }
            }
            .store(in: &cancellables)
    }

    private func activatePrivilegedSubsystems() {
        windowStore.startTracking()
        // Report permission state from the actual event tap. AXIsProcessTrusted()
        // can lag behind an effective grant on macOS 27.x, while CGEventTap creation
        // reflects readiness immediately, so the alive tap is the ground truth.
        hotkeyManager.start()
        updateGestureCapture(for: settingsStore.settings)
        updatePermissionUI(granted: hotkeyManager.isRunning)
        startBackgroundPermissionCheck()
    }

    private func updateGestureCapture(for settings: SwitcherSettings) {
        gestureManager.fingerCount = settings.trackpadGesture.fingerCount
        if settings.trackpadGesture == .disabled {
            gestureManager.stop()
            settingsStore.gestureUnavailable = false
        } else if AXIsProcessTrusted() {
            settingsStore.gestureUnavailable = !gestureManager.start()
        }
    }

    private func startBackgroundPermissionCheck() {
        guard permissionPollTimer == nil else { return }
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard !self.hotkeyManager.isRunning else { return }
                // Attempt tap creation directly instead of trusting a possibly-stale
                // AXIsProcessTrusted() read: tapCreate returns nil until the grant is
                // effective, so a successful start is the authoritative enablement
                // signal and the tap self-heals the moment a grant lands.
                if self.hotkeyManager.start() {
                    self.permissionsController.close()
                    self.activatePrivilegedSubsystems()
                } else {
                    self.updatePermissionUI(granted: false)
                }
            }
        }
    }

    /// WS-014: Re-verify and recover the CGEventTap after macOS sleep/wake.
    private func observeSystemWake() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let recovered = self.hotkeyManager.recoverAfterWake()
                self.updatePermissionUI(granted: recovered)
            }
        }
    }

    /// WS-015: Status text shown in the menu bar when macOS Secure Input is active.
    nonisolated static func secureInputStatusText(enabled: Bool) -> String? {
        enabled ? "Secure Input Active — keyboard shortcuts paused" : nil
    }

    private func refreshSecureInputUI() {
        if let text = Self.secureInputStatusText(enabled: IsSecureEventInputEnabled()) {
            secureInputMenuItem.title = text
            secureInputMenuItem.isHidden = false
        } else {
            secureInputMenuItem.isHidden = true
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshSecureInputUI()
    }

    private func updatePermissionUI(granted: Bool) {
        let permissionName = WindowControlPermission.settingsPaneName()
        if granted {
            permissionMenuItem.title = "\(permissionName): Granted"
            grantPermissionMenuItem.isHidden = true
        } else {
            permissionMenuItem.title = "\(permissionName): Missing"
            grantPermissionMenuItem.isHidden = false
        }
    }

    // MARK: - Switcher Lifecycle

    /// Panel host display per the placement preference (B07).
    private func sessionScreen() -> NSScreen? {
        switch settingsStore.settings.displayPlacement {
        case .activeDisplay: return windowStore.activeDisplayScreen()
        case .pointerDisplay: return windowStore.pointerDisplayScreen()
        case .primaryDisplay: return windowStore.primaryDisplayScreen()
        }
    }

    private func handleKeyboardTrigger(combo: KeyCombo, backward: Bool) {
        let settings = settingsStore.settings
        let profile = settings.resolvedTriggerProfiles.first { candidate in
            guard candidate.isEnabled else { return false }
            if case .keyboard(let candidateCombo) = candidate.trigger {
                return candidateCombo.keyCode == combo.keyCode
                    && candidateCombo.modifiers.withoutShift == combo.modifiers.withoutShift
            }
            return false
        }
        beginSession(with: profile, backward: backward)
    }

    private func handleGestureTrigger(backward: Bool) {
        beginSession(with: settingsStore.settings.activeGestureProfile, backward: backward)
    }

    /// Opens a session governed by the triggering profile (C02): profile filters,
    /// scopes and overrides apply; absent overrides use global defaults.
    private func beginSession(with profile: TriggerProfile?, backward: Bool) {
        guard !panelController.isVisible else {
            panelController.ensureOnScreen()
            viewModel.navigate(backward ? .tabBackward : .tabForward)
            return
        }

        let settings = profile?.resolveSessionSettings(global: settingsStore.settings)
            ?? settingsStore.settings
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let activeDisplayID = windowStore.activeDisplayID()
        let windows = SessionFilter.apply(
            profile: profile,
            global: settingsStore.settings,
            discovered: windowStore.fetchWindows(
                includeMinimized: true,
                ignoredBundleIdentifiers: settings.ignoredBundleIdentifiers,
                scope: .allDisplays,
                includeWindowlessApps: settings.showWindowlessApps
            ),
            activeDisplayID: activeDisplayID,
            frontmostPID: frontmostPID
        )
        guard !windows.isEmpty else { return }

        activeProfile = profile
        sessionFrontmostPID = frontmostPID
        sessionActiveDisplayID = activeDisplayID
        activeSessionID = UUID()
        let screen = sessionScreen()
        let maxWidth = max(260, (screen?.visibleFrame.width ?? 1200) - SwitcherLayoutGeometry.screenMargin * 2)
        viewModel.load(windows: windows, settings: settings, backward: backward)
        viewModel.updateLayoutBounds(maxPanelWidth: maxWidth)
        hotkeyManager.isSwitcherActive = true
        panelController.show(on: screen, appearance: settings.appearance, background: settings.panelBackground)
        if settings.presentationMode == .thumbnails, let sessionID = activeSessionID {
            thumbnailCapture.start(
                windows: viewModel.placedFlatWindows,
                selectedKey: viewModel.selectedKey,
                onImage: { [weak self] key, image in
                    guard let self, self.activeSessionID == sessionID else { return }
                    self.viewModel.thumbnails[key] = image
                },
                onStatus: { [weak self] message in
                    guard let self, self.activeSessionID == sessionID else { return }
                    self.viewModel.thumbnailStatus = message
                }
            )
        }
    }

    private func commitCurrentSelection() {
        let selected = viewModel.selectedWindow
        closeSwitcher()
        if let selected {
            Focuser.focus(selected)
            windowStore.recordFocus(for: selected.key)
        }
    }

    private func commitSelection(_ item: WindowItem) {
        closeSwitcher()
        Focuser.focus(item)
        windowStore.recordFocus(for: item.key)
    }

    /// Executes a session window action (Batch D). Failed or unsupported actions
    /// are reported truthfully and leave the session untouched (D06 fix 5).
    /// The refresh reuses the active session's effective filter and scope
    /// (D06 fix 4) so an action can never make excluded windows reappear.
    private func performWindowAction(_ action: WindowAction, on item: WindowItem) {
        guard panelController.isVisible else { return }
        let result = Focuser.perform(action, on: item)
        guard result == .performed else {
            switch result {
            case .unsupported:
                viewModel.showStatus("\(action.label): not supported")
            case .failed:
                viewModel.showStatus("\(action.label): failed")
            default:
                break
            }
            return
        }

        // AX press and terminate acknowledge a request, not completion. Keep the
        // target visible until discovery confirms it is gone (a save dialog may
        // leave the window and app alive).
        if action == .close || action == .quitApp {
            guard let sessionID = activeSessionID else { return }
            verifyActionCompletion(for: item.key, action: action, sessionID: sessionID, attempt: 0)
            return
        }

        refreshSession()
        if viewModel.searchFilteredWindows.isEmpty {
            closeSwitcher()
        }
    }

    private func verifyActionCompletion(
        for key: WindowKey, action: WindowAction, sessionID: UUID, attempt: Int
    ) {
        let delays: [TimeInterval] = [0.2, 0.7, 1.6]
        guard attempt < delays.count else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delays[attempt]) { [weak self] in
            guard let self, self.activeSessionID == sessionID, self.panelController.isVisible else { return }
            self.refreshSession()
            if !self.viewModel.windows.contains(where: { $0.key == key }) {
                if self.viewModel.searchFilteredWindows.isEmpty { self.closeSwitcher() }
            } else if attempt + 1 < delays.count {
                self.verifyActionCompletion(for: key, action: action, sessionID: sessionID, attempt: attempt + 1)
            } else {
                self.viewModel.showStatus("\(action.label): waiting for application")
            }
        }
    }

    /// Re-fetches and re-filters the visible session with the triggering
    /// profile's effective settings and scope (D06 fix 4).
    private func refreshSession() {
        let profile = activeProfile
        let settings = profile?.resolveSessionSettings(global: settingsStore.settings)
            ?? settingsStore.settings
        let windows = SessionFilter.apply(
            profile: profile,
            global: settingsStore.settings,
            discovered: windowStore.fetchWindows(
                includeMinimized: true,
                ignoredBundleIdentifiers: settings.ignoredBundleIdentifiers,
                scope: .allDisplays,
                includeWindowlessApps: settings.showWindowlessApps
            ),
            activeDisplayID: sessionActiveDisplayID,
            frontmostPID: sessionFrontmostPID
        )
        viewModel.windows = windows
        viewModel.sanitizeSelection()
        panelController.relayoutIfVisible(
            on: sessionScreen(),
            appearance: settings.appearance,
            background: settings.panelBackground
        )
    }

    private func cancelSwitcher() {
        closeSwitcher()
    }

    private func closeSwitcher() {
        thumbnailCapture.stop()
        viewModel.thumbnails = [:]
        viewModel.thumbnailStatus = nil
        hotkeyManager.isSwitcherActive = false
        activeProfile = nil
        sessionFrontmostPID = nil
        sessionActiveDisplayID = nil
        activeSessionID = nil
        panelController.hide()
    }

    // MARK: - Menu Actions

    @objc private func openPermissionsOnboarding() {
        permissionsController.show()
    }

    @objc private func openSettingsWindow() {
        settingsWindowController.show()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
