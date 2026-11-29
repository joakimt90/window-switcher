import AppKit
import ApplicationServices
import Combine
import Foundation

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var permissionMenuItem: NSMenuItem!
    private var grantPermissionMenuItem: NSMenuItem!

    private let settingsStore = SettingsStore()
    private let windowStore = WindowStore()
    private let hotkeyManager = HotkeyManager()
    private let gestureManager = TrackpadGestureManager()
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
        hotkeyManager.stop()
        gestureManager.stop()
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
        let permissionName = WindowControlPermission.settingsPaneName()
        permissionMenuItem = NSMenuItem(title: "\(permissionName): Checking…", action: nil, keyEquivalent: "")
        permissionMenuItem.isEnabled = false
        menu.addItem(permissionMenuItem)

        grantPermissionMenuItem = NSMenuItem(title: "Set Up Window Control…", action: #selector(openPermissionsOnboarding), keyEquivalent: "")
        grantPermissionMenuItem.target = self
        menu.addItem(grantPermissionMenuItem)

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
                    self.panelController.relayoutIfVisible(on: self.sessionScreen(), appearance: newSettings.appearance)
                }
            }
            .store(in: &cancellables)
    }

    private func activatePrivilegedSubsystems() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil

        windowStore.startTracking()
        // Report permission state from the actual event tap. AXIsProcessTrusted()
        // can lag behind an effective grant on macOS 27.x, while CGEventTap creation
        // reflects readiness immediately, so the alive tap is the ground truth.
        hotkeyManager.start()
        updateGestureCapture(for: settingsStore.settings)
        updatePermissionUI(granted: hotkeyManager.isRunning)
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
        permissionPollTimer?.invalidate()
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                // Attempt tap creation directly instead of trusting a possibly-stale
                // AXIsProcessTrusted() read: tapCreate returns nil until the grant is
                // effective, so a successful start is the authoritative enablement
                // signal and the tap self-heals the moment a grant lands.
                if self.hotkeyManager.start() {
                    self.permissionsController.close()
                    self.activatePrivilegedSubsystems()
                }
            }
        }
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
            viewModel.navigate(backward ? .tabBackward : .tabForward)
            return
        }

        let settings = profile?.resolveSessionSettings(global: settingsStore.settings)
            ?? settingsStore.settings
        var windows = SessionFilter.apply(
            profile: profile,
            global: settingsStore.settings,
            discovered: windowStore.fetchWindows(
                includeMinimized: true,
                ignoredBundleIdentifiers: settings.ignoredBundleIdentifiers,
                scope: .allDisplays,
                includeWindowlessApps: settings.showWindowlessApps
            ),
            activeDisplayID: windowStore.activeDisplayID(),
            frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier
        )
        guard !windows.isEmpty else { return }

        activeProfile = profile
        let screen = sessionScreen()
        let maxWidth = max(260, (screen?.visibleFrame.width ?? 1200) - SwitcherLayoutGeometry.screenMargin * 2)
        viewModel.load(windows: windows, settings: settings, backward: backward)
        viewModel.updateLayoutBounds(maxPanelWidth: maxWidth)
        hotkeyManager.isSwitcherActive = true
        panelController.show(on: screen, appearance: settings.appearance)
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

        // Close/quit complete asynchronously: remove the target from the visible
        // session optimistically so selection recovery never keeps a stale target.
        if action == .close || action == .quitApp {
            viewModel.removeWindow(item.key)
        }

        refreshSession()
        if viewModel.searchFilteredWindows.isEmpty {
            closeSwitcher()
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
            activeDisplayID: windowStore.activeDisplayID(),
            frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier
        )
        viewModel.windows = windows
        viewModel.sanitizeSelection()
        panelController.relayoutIfVisible(on: sessionScreen(), appearance: settings.appearance)
    }

    private func cancelSwitcher() {
        closeSwitcher()
    }

    private func closeSwitcher() {
        hotkeyManager.isSwitcherActive = false
        activeProfile = nil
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
