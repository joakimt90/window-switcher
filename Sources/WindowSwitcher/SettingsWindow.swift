import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

/// Hosts the native SwiftUI Settings window from AppKit.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let settingsStore: SettingsStore
    private let onRecordingChanged: (Bool) -> Void

    init(settingsStore: SettingsStore, onRecordingChanged: @escaping (Bool) -> Void) {
        self.settingsStore = settingsStore
        self.onRecordingChanged = onRecordingChanged
        super.init()
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = SettingsRootView(
            settingsStore: settingsStore,
            onRecordingChanged: onRecordingChanged
        )
        let hosting = NSHostingController(rootView: rootView)
        let win = NSWindow(contentViewController: hosting)
        win.title = "WindowSwitcher Settings"
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.contentMinSize = NSSize(width: 620, height: 400)
        win.setContentSize(NSSize(width: 700, height: 460))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }

    func windowWillClose(_ notification: Notification) {
        onRecordingChanged(false)
    }
}
private struct SettingsRootView: View {
    @ObservedObject var settingsStore: SettingsStore
    let onRecordingChanged: (Bool) -> Void
    @State private var selection: SettingsPage? = .switcher

    var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: $selection) { page in
                Label(page.title, systemImage: page.symbol)
                    .tag(page)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 140, ideal: 156, max: 190)
        } detail: {
            let page = selection ?? .switcher
            VStack(alignment: .leading, spacing: 8) {
                Text(page.title)
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                switch page {
                case .switcher:
                    SwitcherSettingsPage(settingsStore: settingsStore)
                case .controls:
                    ShortcutsSettingsTab(
                        settingsStore: settingsStore,
                        onRecordingChanged: onRecordingChanged
                    )
                case .apps:
                    IgnoredAppsSettingsTab(settingsStore: settingsStore)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                case .general:
                    GeneralSettingsTab()
                }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 620, minHeight: 400)
    }
}
private enum SettingsPage: String, CaseIterable, Identifiable {
    case switcher = "Switcher"
    case controls = "Controls"
    case apps = "Apps"
    case general = "General"

    var id: Self { self }
    var title: String { rawValue }

    var symbol: String {
        switch self {
        case .switcher: return "macwindow.on.rectangle"
        case .controls: return "command"
        case .apps: return "square.grid.2x2"
        case .general: return "gearshape"
        }
    }
}

// MARK: - Switcher

private struct SwitcherSettingsPage: View {
    @ObservedObject var settingsStore: SettingsStore

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Panel size", selection: $settingsStore.settings.panelSize) {
                    ForEach(SwitcherPanelSize.allCases, id: \.self) { size in
                        Text(size.label).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Panel appearance", selection: $settingsStore.settings.appearance) {
                    ForEach(SwitcherAppearance.allCases, id: \.self) { appearance in
                        Text(appearance.label).tag(appearance)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Windows") {
                Picker("Presentation", selection: Binding(
                    get: { settingsStore.settings.presentationMode },
                    set: { newMode in
                        settingsStore.settings.presentationMode = newMode
                        settingsStore.settings.groupByApp = newMode.usesGroupedColumns
                    }
                )) {
                    ForEach(PresentationMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }

                Stepper(
                    "Max rows per stack: \(settingsStore.settings.maxStackRows)",
                    value: $settingsStore.settings.maxStackRows,
                    in: 1...20
                )

                Toggle("Show minimized windows", isOn: $settingsStore.settings.showMinimized)

                Picker("Scope", selection: $settingsStore.settings.displayScope) {
                    ForEach(DisplayScope.allCases, id: \.self) { scope in
                        Text(scope.label).tag(scope)
                    }
                }
            }

            Section("Placement & Titles") {
                Picker("Panel placement", selection: $settingsStore.settings.displayPlacement) {
                    ForEach(DisplayPlacement.allCases, id: \.self) { placement in
                        Text(placement.label).tag(placement)
                    }
                }
                Picker("Row text", selection: $settingsStore.settings.titleDisplay) {
                    ForEach(TitleDisplay.allCases, id: \.self) { display in
                        Text(display.label).tag(display)
                    }
                }
                Toggle("Show state indicators", isOn: $settingsStore.settings.showStateIndicators)
                Toggle("Include apps without windows", isOn: $settingsStore.settings.showWindowlessApps)
            }

            Section {
                Picker("Sort order", selection: $settingsStore.settings.sortOrder) {
                    ForEach(AppSortOrder.allCases, id: \.self) { order in
                        Text(order.label).tag(order)
                    }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("Windows in an app stack are ordered by last use.")
            }

            Section {
                Picker("When modifier keys are released", selection: $settingsStore.settings.modifierReleaseBehavior) {
                    ForEach(ModifierReleaseBehavior.allCases, id: \.self) { behavior in
                        Text(behavior.label).tag(behavior)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - General

private struct GeneralSettingsTab: View {
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { updateLaunchAtLogin(enabled: $0) }
                ))
                if let loginItemError {
                    Text(loginItemError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func updateLaunchAtLogin(enabled: Bool) {
        loginItemError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginItemError = "Could not update Login Item: \(error.localizedDescription)"
        }
    }
}

// MARK: - Shortcuts Tab

private struct ShortcutsSettingsTab: View {
    @ObservedObject var settingsStore: SettingsStore
    let onRecordingChanged: (Bool) -> Void

    @State private var recordingSlot: Int?
    @State private var errorSlot1: String?
    @State private var errorSlot2: String?
    @State private var keyMonitor: Any?

    var body: some View {
        Form {
            Section {
                shortcutRow(
                    title: "Shortcut 1",
                    slot: 1,
                    binding: settingsStore.settings.shortcutSlot1,
                    errorMessage: errorSlot1
                )

                shortcutRow(
                    title: "Shortcut 2",
                    slot: 2,
                    binding: settingsStore.settings.shortcutSlot2,
                    errorMessage: errorSlot2
                )
            } header: {
                Text("Keyboard shortcuts")
            } footer: {
                Text("Hold the modifier keys and press the shortcut key to open the switcher. Press again to cycle forward, or with Shift to cycle back. Use the shortcut menu to set ⌘Tab if the recorder cannot capture it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Open with", selection: $settingsStore.settings.trackpadGesture) {
                    ForEach(TrackpadGesture.allCases, id: \.self) { gesture in
                        Text(gesture.label).tag(gesture)
                    }
                }
                if settingsStore.gestureUnavailable {
                    Text("Trackpad gestures are unavailable. Check that your trackpad is connected, then restart WindowSwitcher.")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Trackpad gesture")
            } footer: {
                Text("Swipe vertically with the selected number of fingers to open the switcher. Use Tab, arrow keys, or the pointer to choose a window, then press Return or click to switch.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onDisappear {
            stopRecording()
        }
    }

    @ViewBuilder
    private func shortcutRow(
        title: String,
        slot: Int,
        binding: ShortcutBinding?,
        errorMessage: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Button(action: {
                    if recordingSlot == slot {
                        stopRecording()
                    } else {
                        startRecording(slot: slot)
                    }
                }) {
                    Text(buttonLabel(slot: slot, binding: binding))
                        .frame(minWidth: 120)
                }
                .buttonStyle(.bordered)
                .tint(recordingSlot == slot ? .accentColor : nil)

                Menu {
                    Button("Use ⌘Tab") {
                        stopRecording()
                        _ = saveShortcut(
                            KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command]),
                            slot: slot
                        )
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("\(title) options")

                if binding != nil {
                    Button(action: {
                        clearSlot(slot)
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Disable this shortcut")
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func buttonLabel(slot: Int, binding: ShortcutBinding?) -> String {
        if recordingSlot == slot {
            return "Press shortcut…"
        }
        return binding?.keyCombo?.displayString ?? "Disabled"
    }

    private func startRecording(slot: Int) {
        stopRecording()
        recordingSlot = slot
        if slot == 1 { errorSlot1 = nil } else { errorSlot2 = nil }
        onRecordingChanged(true)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) && modifiers(from: event.modifierFlags).isEmpty {
                stopRecording()
                return nil
            }

            let mods = modifiers(from: event.modifierFlags)
            let combo = KeyCombo(keyCode: event.keyCode, modifiers: mods)
            if saveShortcut(combo, slot: slot) {
                stopRecording()
            }
            return nil
        }
    }

    private func saveShortcut(_ combo: KeyCombo, slot: Int) -> Bool {
        let otherSlot = slot == 1 ? settingsStore.settings.shortcutSlot2 : settingsStore.settings.shortcutSlot1
        if let error = ShortcutValidator.validate(combo, otherSlot: otherSlot) {
            if slot == 1 { errorSlot1 = error.localizedDescription }
            else { errorSlot2 = error.localizedDescription }
            return false
        }

        let binding = ShortcutBinding(trigger: .keyCombo(combo), action: .showSwitcher)
        if slot == 1 {
            settingsStore.settings.shortcutSlot1 = binding
            errorSlot1 = nil
        } else {
            settingsStore.settings.shortcutSlot2 = binding
            errorSlot2 = nil
        }
        return true
    }

    private func stopRecording() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if recordingSlot != nil {
            recordingSlot = nil
            onRecordingChanged(false)
        }
    }

    private func clearSlot(_ slot: Int) {
        if recordingSlot == slot {
            stopRecording()
        }
        if slot == 1 {
            settingsStore.settings.shortcutSlot1 = nil
            errorSlot1 = nil
        } else {
            settingsStore.settings.shortcutSlot2 = nil
            errorSlot2 = nil
        }
    }

    private func modifiers(from flags: NSEvent.ModifierFlags) -> KeyModifiers {
        var result: KeyModifiers = []
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.shift) { result.insert(.shift) }
        return result
    }
}

// MARK: - Apps (Ignore List) Tab

private struct IgnoredAppInfo: Identifiable {
    let bundleID: String
    let name: String
    let icon: NSImage?

    var id: String { bundleID }
}

private struct IgnoredAppsSettingsTab: View {
    @ObservedObject var settingsStore: SettingsStore
    @State private var runningApps: [IgnoredAppInfo] = []

    private var ignoredInfos: [IgnoredAppInfo] {
        settingsStore.settings.ignoredBundleIdentifiers.map { resolveAppInfo(bundleID: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Ignored applications will never appear in the switcher.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu("Add…") {
                    let available = runningApps.filter {
                        !settingsStore.settings.ignoredBundleIdentifiers.contains($0.bundleID)
                    }
                    if !available.isEmpty {
                        Section("Running Applications") {
                            ForEach(available) { app in
                                Button(app.name) {
                                    settingsStore.addIgnoredBundleID(app.bundleID)
                                }
                            }
                        }
                        Divider()
                    }
                    Button("Choose Application…") {
                        pickApplicationFromDisk()
                    }
                }
                .menuStyle(.borderedButton)
                .fixedSize()
            }

            if ignoredInfos.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text("No ignored applications")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.primary.opacity(0.03))
                )
            } else {
                List {
                    ForEach(ignoredInfos) { app in
                        HStack(spacing: 10) {
                            if let icon = app.icon {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 24, height: 24)
                            } else {
                                Image(systemName: "app.dashed")
                                    .resizable()
                                    .frame(width: 24, height: 24)
                                    .foregroundStyle(.secondary)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name)
                                    .font(.body)
                                Text(app.bundleID)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button("Remove") {
                                settingsStore.removeIgnoredBundleID(app.bundleID)
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.red)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            refreshRunningApps()
        }
    }

    private func refreshRunningApps() {
        let selfBundleID = Bundle.main.bundleIdentifier
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != selfBundleID }
            .compactMap { app -> IgnoredAppInfo? in
                guard let bid = app.bundleIdentifier else { return nil }
                return IgnoredAppInfo(
                    bundleID: bid,
                    name: app.localizedName ?? bid,
                    icon: app.icon
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        var seen: Set<String> = []
        runningApps = apps.filter { seen.insert($0.bundleID).inserted }
    }

    private func resolveAppInfo(bundleID: String) -> IgnoredAppInfo {
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleID }) {
            return IgnoredAppInfo(
                bundleID: bundleID,
                name: running.localizedName ?? bundleID,
                icon: running.icon
            )
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let name = FileManager.default.displayName(atPath: url.path)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            return IgnoredAppInfo(bundleID: bundleID, name: name, icon: icon)
        }
        return IgnoredAppInfo(bundleID: bundleID, name: bundleID, icon: nil)
    }

    private func pickApplicationFromDisk() {
        let panel = NSOpenPanel()
        panel.title = "Choose Application to Ignore"
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        if panel.runModal() == .OK, let url = panel.url,
           let bundleID = Bundle(url: url)?.bundleIdentifier {
            settingsStore.addIgnoredBundleID(bundleID)
        }
    }
}
