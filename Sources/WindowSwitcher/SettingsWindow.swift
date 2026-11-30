import AppKit
import Carbon.HIToolbox
import CoreGraphics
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
    @State private var captureAccessGranted = CGPreflightScreenCaptureAccess()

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
                Picker("Panel background", selection: $settingsStore.settings.panelBackground) {
                    ForEach(PanelBackground.allCases, id: \.self) { background in
                        Text(background.label).tag(background)
                    }
                }
                Text("Frosted is the current look. Semi-transparent shows more behind the panel. Transparent removes the panel surface; window tiles stay visible.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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

            Section {
                HStack {
                    Text("Screen Recording access")
                    Spacer()
                    Text(captureAccessGranted ? "Granted" : "Not granted")
                        .foregroundStyle(.secondary)
                }
                Button("Request access for thumbnails") {
                    captureAccessGranted = CGRequestScreenCaptureAccess()
                }
                Button("Open Screen Recording settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
            } header: {
                Text("Thumbnails")
            } footer: {
                Text("Only Thumbnails mode captures windows. If access is denied or a window cannot be captured, its app icon remains available. Quit and relaunch WindowSwitcher after granting access.")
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
        .onAppear { captureAccessGranted = CGPreflightScreenCaptureAccess() }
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

    @State private var recordingProfileID: UUID?
    @State private var profileErrors: [UUID: String] = [:]
    @State private var expandedIDs: Set<UUID> = []
    @State private var keyMonitor: Any?
    @State private var recordingAction: WindowAction?
    @State private var actionBindingErrors: [WindowAction: String] = [:]

    private var profiles: [TriggerProfile] {
        settingsStore.settings.resolvedTriggerProfiles
    }

    private var actionBindingIssues: [WindowAction: String] {
        WindowActionBindingValidator.issues(in: settingsStore.settings.sessionActionKeys)
            .mapValues { issue in
                switch issue {
                case .duplicateKeycode: return "Already used by another action."
                }
            }
    }

    var body: some View {
        Form {
            Section {
                ForEach(profilesBinding) { profileBinding in
                    profileDisclosure(profileBinding)
                }
                HStack {
                    Spacer()
                    Button("Add keyboard profile") {
                        addKeyboardProfile()
                    }
                    .disabled(keyboardCount >= TriggerProfileValidator.maxKeyboardProfiles)
                }
            } header: {
                Text("Trigger Profiles")
            } footer: {
                Text("Up to \(TriggerProfileValidator.maxKeyboardProfiles) keyboard profiles plus one gesture. Conflicting enabled shortcuts are rejected, never reassigned. Shift reverses cycling while the trigger is held.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Open with", selection: Binding(
                    get: { settingsStore.settings.trackpadGesture },
                    set: { newValue in
                        settingsStore.settings.trackpadGesture = newValue
                        mutateProfiles { list in
                            if newValue == .disabled {
                                list.removeAll { $0.trigger.isGesture }
                            } else if let idx = list.firstIndex(where: { $0.trigger.isGesture }) {
                                list[idx].trigger = .gesture(newValue)
                            } else {
                                list.append(TriggerProfile(name: "Gesture", trigger: .gesture(newValue)))
                            }
                        }
                    }
                )) {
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

            Section {
                Toggle("Select on hover", isOn: $settingsStore.settings.hoverSelectionEnabled)
                Toggle("Show minimized windows", isOn: $settingsStore.settings.showMinimized)
                Toggle("Show hidden-app windows", isOn: $settingsStore.settings.showHiddenWindows)
                Toggle("Show full-screen windows", isOn: $settingsStore.settings.showFullscreenWindows)
                Toggle("Include apps without windows", isOn: $settingsStore.settings.showWindowlessApps)
                Picker("Suspended windows", selection: $settingsStore.settings.minimizedPlacement) {
                    ForEach(MinimizedPlacement.allCases, id: \.self) { placement in
                        Text(placement.label).tag(placement)
                    }
                }
            } header: {
                Text("Global defaults")
            } footer: {
                Text("Profiles inherit these choices unless they override them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Enable search", isOn: $settingsStore.settings.searchEnabled)
                ForEach(WindowAction.allCases, id: \.self) { action in
                    HStack {
                        Text(action.label)
                        Spacer()
                        Button {
                            if recordingAction == action {
                                stopRecording()
                            } else {
                                startActionRecording(action)
                            }
                        } label: {
                            Text(recordingAction == action ? "Press key…" : actionKeyLabel(action))
                                .frame(minWidth: 100)
                        }
                        .buttonStyle(.bordered)
                        .tint(recordingAction == action ? .accentColor : nil)
                        Button(role: .destructive) {
                            settingsStore.settings.sessionActionKeys[action] = nil
                            refreshActionBindingErrors()
                        } label: {
                            Image(systemName: "xmark.circle")
                        }
                        .buttonStyle(.borderless)
                        .disabled(settingsStore.settings.sessionActionKeys[action] == nil)
                        .help("Unbind action key")
                    }
                    if let error = actionBindingErrors[action] {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            } header: {
                Text("Search & window actions")
            } footer: {
                Text("While search is enabled, typed characters always filter the list and never fire actions. With search off, the keys above trigger their action during a switcher session. Conflicting bindings are rejected, never reassigned.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            materializeProfilesIfNeeded()
            refreshActionBindingErrors()
        }
        .onDisappear {
            stopRecording()
        }
    }

    // Editing binding over the stored profile list (materialized once from migration).
    private var profilesBinding: Binding<[TriggerProfile]> {
        Binding(
            get: { settingsStore.settings.triggerProfiles ?? settingsStore.settings.resolvedTriggerProfiles },
            set: { newValue in
                settingsStore.settings.triggerProfiles = newValue
                refreshValidationIssues(for: newValue)
            }
        )
    }

    private var keyboardCount: Int {
        profiles.filter { $0.trigger.isKeyboard }.count
    }

    // MARK: - Profile row

    @ViewBuilder
    private func profileDisclosure(_ profile: Binding<TriggerProfile>) -> some View {
        let id = profile.wrappedValue.id
        DisclosureGroup(
            isExpanded: Binding(
                get: { expandedIDs.contains(id) },
                set: { if $0 { expandedIDs.insert(id) } else { expandedIDs.remove(id) } }
            )
        ) {
            profileDetail(profile)
        } label: {
            HStack {
                    Toggle("", isOn: profile.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.wrappedValue.name)
                        .font(.body)
                    Text(profile.wrappedValue.trigger.displayString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let error = profileErrors[id] {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                        .help(error)
                }
                if profile.wrappedValue.trigger.isKeyboard {
                    Button(role: .destructive) {
                        removeProfile(id)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove profile")
                }
            }
        }
    }

    @ViewBuilder
    private func profileDetail(_ profile: Binding<TriggerProfile>) -> some View {
        let id = profile.wrappedValue.id
        VStack(alignment: .leading, spacing: 8) {
            if profile.wrappedValue.trigger.isKeyboard {
                HStack {
                    Text("Shortcut")
                    Spacer()
                    Button(action: {
                        if recordingProfileID == id {
                            stopRecording()
                        } else {
                            startRecording(profileID: id)
                        }
                    }) {
                        Text(recordingProfileID == id ? "Press shortcut…" : triggerButtonLabel(profile.wrappedValue))
                            .frame(minWidth: 120)
                    }
                    .buttonStyle(.bordered)
                    .tint(recordingProfileID == id ? .accentColor : nil)

                    Menu {
                        Button("Use ⌘Tab") {
                            stopRecording()
                            _ = saveTrigger(KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command]), for: id)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                if let error = profileErrors[id] {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Picker("Apps", selection: profile.appScope) {
                ForEach(AppScope.allCases, id: \.self) { scope in
                    Text(scope.label).tag(scope)
                }
            }
            Picker("Displays", selection: profile.displayScope) {
                ForEach(DisplayScope.allCases, id: \.self) { scope in
                    Text(scope.label).tag(scope)
                }
            }
            overridePicker("Minimized", value: profile.showMinimized)
            overridePicker("Hidden", value: profile.showHidden)
            overridePicker("Full screen", value: profile.showFullscreen)
            overridePicker("Windowless apps", value: profile.includeWindowlessApps)
            optionalValuePicker("Suspended order", value: profile.minimizedPlacement, cases: MinimizedPlacement.allCases)
            optionalValuePicker("Presentation", value: profile.presentationOverride, cases: PresentationMode.allCases)
            optionalValuePicker("Panel size", value: profile.sizeOverride, cases: SwitcherPanelSize.allCases)
            optionalValuePicker("Theme", value: profile.themeOverride, cases: SwitcherAppearance.allCases)
            optionalValuePicker("On release", value: profile.releaseBehaviorOverride, cases: ModifierReleaseBehavior.allCases)
            overridePicker("Hover selects", value: profile.hoverSelectOverride)

            TextField("Profile name", text: profile.name)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Profile mutations

    private func materializeProfilesIfNeeded() {
        if settingsStore.settings.triggerProfiles == nil {
            settingsStore.settings.triggerProfiles = settingsStore.settings.resolvedTriggerProfiles
            refreshValidationIssues(for: settingsStore.settings.triggerProfiles ?? [])
        }
    }

    private func addKeyboardProfile() {
        guard keyboardCount < TriggerProfileValidator.maxKeyboardProfiles else { return }
        let profile = TriggerProfile(
            name: "Profile \(keyboardCount + 1)",
            isEnabled: false,
            trigger: .keyboard(KeyCombo(keyCode: UInt16(kVK_ANSI_T), modifiers: [.command, .option]))
        )
        mutateProfiles { $0.append(profile) }
        expandedIDs.insert(profile.id)
    }

    private func removeProfile(_ id: UUID) {
        if recordingProfileID == id { stopRecording() }
        mutateProfiles { $0.removeAll { $0.id == id } }
        profileErrors[id] = nil
    }

    private func mutateProfiles(_ change: (inout [TriggerProfile]) -> Void) {
        var list = settingsStore.settings.resolvedTriggerProfiles
        change(&list)
        settingsStore.settings.triggerProfiles = list
        refreshValidationIssues(for: list)
    }

    private func refreshValidationIssues(for list: [TriggerProfile]) {
        let issues = TriggerProfileValidator.issues(in: list)
        var messages: [UUID: String] = [:]
        for (id, issue) in issues {
            switch issue {
            case .duplicateBinding: messages[id] = "Already used by another enabled profile."
            case .tooManyKeyboardProfiles: messages[id] = "More than \(TriggerProfileValidator.maxKeyboardProfiles) keyboard profiles."
            case .ambiguousGesture: messages[id] = "Duplicate gesture trigger."
            }
        }
        profileErrors = messages
    }

    // MARK: - Trigger recording

    private func triggerButtonLabel(_ profile: TriggerProfile) -> String {
        if case .keyboard(let combo) = profile.trigger {
            return combo.displayString
        }
        return "Disabled"
    }

    private func startRecording(profileID: UUID) {
        stopRecording()
        recordingProfileID = profileID
        profileErrors[profileID] = nil
        onRecordingChanged(true)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) && modifiers(from: event.modifierFlags).isEmpty {
                stopRecording()
                return nil
            }

            let mods = modifiers(from: event.modifierFlags)
            let combo = KeyCombo(keyCode: event.keyCode, modifiers: mods)
            if saveTrigger(combo, for: profileID) {
                stopRecording()
            }
            return nil
        }
    }

    private func saveTrigger(_ combo: KeyCombo, for profileID: UUID) -> Bool {
        var list = settingsStore.settings.resolvedTriggerProfiles
        guard let idx = list.firstIndex(where: { $0.id == profileID }) else { return false }

        let conflicts = list.contains { other in
            guard other.id != profileID, other.isEnabled, case .keyboard(let otherCombo) = other.trigger else { return false }
            return otherCombo.keyCode == combo.keyCode
                && otherCombo.modifiers.withoutShift == combo.modifiers.withoutShift
        }
        if conflicts {
            profileErrors[profileID] = "Already used by another enabled profile."
            return false
        }

        list[idx].trigger = .keyboard(combo)
        list[idx].isEnabled = true
        settingsStore.settings.triggerProfiles = list
        refreshValidationIssues(for: list)
        return true
    }

    private func stopRecording() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if recordingProfileID != nil {
            recordingProfileID = nil
            onRecordingChanged(false)
        }
        recordingAction = nil
    }

    // MARK: - Action-key recording (D06 fix 2)

    private func actionKeyLabel(_ action: WindowAction) -> String {
        guard let code = settingsStore.settings.sessionActionKeys[action] else {
            return "None"
        }
        return Self.keyLabel(forCode: code)
    }

    /// Readable label for a bare ANSI keycode (D06 fix 2). Covers the common
    /// ANSI set; unknown codes fall back to their numeric value.
    static func keyLabel(forCode code: UInt16) -> String {
        let labels: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_S: "S", kVK_ANSI_D: "D", kVK_ANSI_F: "F",
            kVK_ANSI_H: "H", kVK_ANSI_G: "G", kVK_ANSI_Z: "Z", kVK_ANSI_X: "X",
            kVK_ANSI_C: "C", kVK_ANSI_V: "V", kVK_ANSI_B: "B", kVK_ANSI_Q: "Q",
            kVK_ANSI_W: "W", kVK_ANSI_E: "E", kVK_ANSI_R: "R", kVK_ANSI_Y: "Y",
            kVK_ANSI_T: "T", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
            kVK_ANSI_4: "4", kVK_ANSI_6: "6", kVK_ANSI_5: "5", kVK_ANSI_Equal: "=",
            kVK_ANSI_9: "9", kVK_ANSI_7: "7", kVK_ANSI_Minus: "-", kVK_ANSI_8: "8",
            kVK_ANSI_0: "0", kVK_ANSI_RightBracket: "]", kVK_ANSI_O: "O",
            kVK_ANSI_U: "U", kVK_ANSI_LeftBracket: "[", kVK_ANSI_I: "I",
            kVK_ANSI_P: "P", kVK_ANSI_L: "L", kVK_ANSI_J: "J", kVK_ANSI_Quote: "'",
            kVK_ANSI_K: "K", kVK_ANSI_Semicolon: ";", kVK_ANSI_Backslash: "\\",
            kVK_ANSI_Comma: ",", kVK_ANSI_Slash: "/", kVK_ANSI_N: "N", kVK_ANSI_M: "M",
            kVK_ANSI_Period: ".", kVK_ANSI_Grave: "`",
            kVK_Space: "Space"
        ]
        return labels[Int(code)] ?? "Key \(code)"
    }

    private func startActionRecording(_ action: WindowAction) {
        stopRecording()
        recordingAction = action
        actionBindingErrors[action] = nil
        onRecordingChanged(true)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) && modifiers(from: event.modifierFlags).isEmpty {
                stopRecording()
                return nil
            }
            if saveActionKey(event.keyCode, for: action) {
                stopRecording()
            }
            return nil
        }
    }

    private func saveActionKey(_ code: UInt16, for action: WindowAction) -> Bool {
        // Bare printable keys only: action keys are compared against the raw
        // session keycode, so modifiers would make the binding unreachable.
        let mods = modifiers(from: NSApp.currentEvent?.modifierFlags ?? [])
        guard mods.isEmpty else {
            actionBindingErrors[action] = "Use a plain key (no modifiers)."
            return false
        }
        var bindings = settingsStore.settings.sessionActionKeys
        let conflict = bindings.first { otherAction, otherCode in
            otherAction != action && otherCode == code
        }
        if let conflict = conflict {
            actionBindingErrors[action] = "Already used by “\(conflict.key.label)”."
            refreshActionBindingErrors()
            return false
        }
        bindings[action] = code
        settingsStore.settings.sessionActionKeys = bindings
        refreshActionBindingErrors()
        return true
    }

    private func refreshActionBindingErrors() {
        actionBindingErrors = actionBindingIssues
    }

    // MARK: - Override controls

    private func overridePicker(_ title: String, value: Binding<Bool?>) -> some View {
        Picker(title, selection: value) {
            Text("Use global default").tag(Bool?.none)
            Text("On").tag(Bool?.some(true))
            Text("Off").tag(Bool?.some(false))
        }
    }

    private func optionalValuePicker<Value: Hashable & ProfileOverrideOption>(
        _ title: String,
        value: Binding<Value?>,
        cases: [Value]
    ) -> some View {
        Picker(title, selection: value) {
            Text("Use global default").tag(Value?.none)
            ForEach(cases, id: \.self) { option in
                Text(option.label).tag(Value?.some(option))
            }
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
                VStack(alignment: .leading, spacing: 3) {
                    Text("Hide apps from the switcher")
                        .font(.headline)
                    Text("Windows from apps on this list will not appear. Add an open app, or choose one from Applications.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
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
                    Image(systemName: "eye")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("All apps can appear")
                        .font(.callout.weight(.medium))
                    Text("Add an app here only if you never want to see its windows in the switcher.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 300)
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

        Form {
            Section {
                HStack {
                    Text("When one of these apps is active, it handles its own keyboard shortcuts. Its windows can still appear in the switcher. Useful for virtual machines and remote desktops.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu("Add…") {
                        ForEach(runningApps.filter { !settingsStore.settings.foregroundTriggerExceptions.contains($0.bundleID) }) { app in
                            Button(app.name) {
                                settingsStore.settings.foregroundTriggerExceptions.append(app.bundleID)
                            }
                        }
                    }
                    .menuStyle(.borderedButton)
                    .fixedSize()
                }

                if settingsStore.settings.foregroundTriggerExceptions.isEmpty {
                    Text("No exceptions — WindowSwitcher shortcuts work while any app is active.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(settingsStore.settings.foregroundTriggerExceptions, id: \.self) { bundleID in
                        HStack {
                            Text(resolveAppInfo(bundleID: bundleID).name)
                            Text(bundleID)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Remove") {
                                settingsStore.settings.foregroundTriggerExceptions.removeAll { $0 == bundleID }
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.red)
                        }
                    }
                }
            } header: {
                Text("Keyboard shortcut exceptions")
            }
        }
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
