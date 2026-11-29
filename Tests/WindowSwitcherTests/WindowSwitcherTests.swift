import Carbon.HIToolbox
import XCTest
@testable import WindowSwitcher

@MainActor
final class WindowSwitcherTests: XCTestCase {
    func testWindowControlPermissionPaneName() {
        let cases = [
            (15, 0, 0, "Accessibility"),
            (27, 0, 0, "Device Control and Data Access"),
            (27, 2, 1, "Device Control and Data Access"),
            (27, 3, 0, "Accessibility")
        ]

        for (major, minor, patch, expected) in cases {
            let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: patch)
            XCTAssertEqual(WindowControlPermission.settingsPaneName(for: version), expected)
        }
    }

    private func makeWindow(
        pid: pid_t,
        wid: CGWindowID,
        app: String,
        bundleID: String? = nil,
        launchDate: Date? = nil,
        title: String,
        displayID: CGDirectDisplayID = 1,
        rank: Int
    ) -> WindowItem {
        WindowItem(
            key: WindowKey(pid: pid, windowID: wid),
            pid: pid,
            appName: app,
            bundleIdentifier: bundleID ?? "com.test.\(app.lowercased())",
            launchDate: launchDate,
            appIcon: nil,
            title: title,
            windowID: wid,
            displayID: displayID,
            isMinimized: false,
            mruRank: rank,
            axElement: nil
        )
    }

    // MARK: - Settings Migration & Persistence

    func testAppearanceDefaultsPersistenceAndInvalidValues() throws {
        let suiteName = "WindowSwitcherAppearance.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let missingLegacy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        let initial = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        XCTAssertEqual(initial.settings.panelSize, .medium)
        XCTAssertEqual(initial.settings.appearance, .system)

        initial.settings.panelSize = .large
        initial.settings.appearance = .dark
        let restored = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        XCTAssertEqual(restored.settings.panelSize, .large)
        XCTAssertEqual(restored.settings.appearance, .dark)

        var payload = try XCTUnwrap(defaults.data(forKey: "WindowSwitcher.settings.v2"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        json["panelSize"] = "unrecognized"
        json["appearance"] = "unrecognized"
        payload = try JSONSerialization.data(withJSONObject: json)
        defaults.set(payload, forKey: "WindowSwitcher.settings.v2")
        let recovered = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        XCTAssertEqual(recovered.settings.panelSize, .medium)
        XCTAssertEqual(recovered.settings.appearance, .system)
    }

    func testPanelSizeChangesWrapping() {
        let width: CGFloat = 480
        XCTAssertEqual(SwitcherLayoutGeometry.groupedColumnsPerRow(maxPanelWidth: width, scale: 1), 1)
        XCTAssertEqual(SwitcherLayoutGeometry.groupedColumnsPerRow(maxPanelWidth: width, scale: 0.85), 2)
        XCTAssertEqual(SwitcherLayoutGeometry.groupedColumnsPerRow(maxPanelWidth: width, scale: 1.15), 1)
    }

    func testSettingsMigrationRunsOnceAndNeverRereadsJSON() throws {
        let suiteName = "WindowSwitcherTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("WindowSwitcherMigration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let legacyURL = tempDir.appendingPathComponent("settings.json")
        let legacyPayload = """
        {
          "groupByApp": false,
          "maxStackRows": 4,
          "showMinimized": false,
          "scope": "activeDisplay"
        }
        """
        try legacyPayload.data(using: .utf8)!.write(to: legacyURL)

        // First launch migrates from settings.json
        let store1 = SettingsStore(defaults: defaults, legacyJSONURL: legacyURL)
        XCTAssertFalse(store1.settings.groupByApp)
        XCTAssertEqual(store1.settings.maxStackRows, 4)
        XCTAssertFalse(store1.settings.showMinimized)
        XCTAssertEqual(store1.settings.displayScope, .activeDisplay)
        XCTAssertEqual(store1.settings.shortcutSlot1, .defaultOptionTab)
        XCTAssertNil(store1.settings.shortcutSlot2)
        XCTAssertEqual(store1.settings.trackpadGesture, .disabled)

        // Modify UserDefaults via store1 and overwrite settings.json with conflicting values
        store1.settings.groupByApp = true
        store1.settings.trackpadGesture = .fourFingerVertical
        let changedPayload = #"{"groupByApp": false, "maxStackRows": 9}"#
        try changedPayload.data(using: .utf8)!.write(to: legacyURL)

        // Second launch must read UserDefaults and ignore settings.json
        let store2 = SettingsStore(defaults: defaults, legacyJSONURL: legacyURL)
        XCTAssertTrue(store2.settings.groupByApp)
        XCTAssertEqual(store2.settings.maxStackRows, 4)
        XCTAssertEqual(store2.settings.trackpadGesture, .fourFingerVertical)
    }

    // MARK: - Shortcut Validation

    func testShortcutValidation() {
        let noMod = KeyCombo(keyCode: UInt16(kVK_ANSI_A), modifiers: [])
        XCTAssertEqual(ShortcutValidator.validate(noMod, otherSlot: nil), .missingModifier)

        let cmdTab = KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command])
        XCTAssertNil(ShortcutValidator.validate(cmdTab, otherSlot: nil))

        let cmdShiftTab = KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command, .shift])
        XCTAssertNil(ShortcutValidator.validate(cmdShiftTab, otherSlot: nil))
        let commandTabBinding = ShortcutBinding(trigger: .keyCombo(cmdTab), action: .showSwitcher)
        XCTAssertEqual(ShortcutValidator.validate(cmdShiftTab, otherSlot: commandTabBinding), .duplicateShortcut)

        let optTab = KeyCombo.optionTab
        XCTAssertEqual(
            ShortcutValidator.validate(optTab, otherSlot: .defaultOptionTab),
            .duplicateShortcut
        )

        let ctrlSpace = KeyCombo(keyCode: UInt16(kVK_Space), modifiers: [.control])
        XCTAssertNil(ShortcutValidator.validate(ctrlSpace, otherSlot: .defaultOptionTab))
    }

    func testVerticalGestureRequiresMatchingFingersAndDirection() {
        func frame(_ count: Int, x: CGFloat, y: CGFloat) -> [GestureTouchPoint] {
            (0..<count).map { GestureTouchPoint(id: String($0), position: CGPoint(x: x, y: y)) }
        }

        var detector = GestureTriggerKernel()
        XCTAssertNil(detector.handle(touches: frame(2, x: 0, y: 0), fingerCount: 3))
        XCTAssertNil(detector.handle(touches: frame(3, x: 0, y: 0), fingerCount: 3))
        XCTAssertNil(detector.handle(touches: frame(3, x: 0.10, y: 0.01), fingerCount: 3))
        XCTAssertNil(detector.handle(touches: frame(3, x: 0.10, y: 0.20), fingerCount: 3))

        XCTAssertNil(detector.handle(touches: [], fingerCount: 3))
        XCTAssertNil(detector.handle(touches: frame(3, x: 0, y: 0), fingerCount: 3))
        XCTAssertEqual(detector.handle(touches: frame(3, x: 0.01, y: 0.10), fingerCount: 3), .up)
        XCTAssertNil(detector.handle(touches: frame(3, x: 0.01, y: 0.20), fingerCount: 3))

        detector.reset()
        XCTAssertNil(detector.handle(touches: frame(4, x: 0, y: 0), fingerCount: 4))
        XCTAssertEqual(detector.handle(touches: frame(4, x: 0, y: -0.10), fingerCount: 4), .down)
    }

    // MARK: - Keyboard Routing (RP1: Command+Tab activation)

    private func binding(_ combo: KeyCombo) -> ShortcutBinding {
        ShortcutBinding(trigger: .keyCombo(combo), action: .showSwitcher)
    }

    private static let commandTab = KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command])

    func testCommandTabMatchingForwardAndShiftReverse() {
        let hk = HotkeyManager()
        hk.updateBindings([binding(Self.commandTab)])

        let forward = hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.command])
        XCTAssertEqual(forward, .activateOrCycle(backward: false, requiredModifiers: [.command]))

        let reverse = hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.command, .shift])
        XCTAssertEqual(reverse, .activateOrCycle(backward: true, requiredModifiers: [.command]))
    }

    func testDefaultOptionTabMatching() {
        let hk = HotkeyManager()
        // The single default slot is Option+Tab when no bindings have been updated.
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.option]),
            .activateOrCycle(backward: false, requiredModifiers: [.option])
        )
    }

    func testUnclaimedShortcutPassesThroughToNative() {
        let hk = HotkeyManager()

        // No enabled slot claims Command+Tab: native macOS switching must remain.
        hk.updateBindings([])
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.command]), .passThrough)

        // Even when Command+Tab is claimed, unrelated combos pass through untouched.
        hk.updateBindings([binding(Self.commandTab)])
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.option]), .passThrough)
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_A), modifiers: [.command]), .passThrough)
    }

    func testNavigationKeysWhileSwitcherActive() {
        let hk = HotkeyManager()
        hk.isSwitcherActive = true

        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: []), .navigate(.tabForward))
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.shift]), .navigate(.tabBackward))
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_LeftArrow), modifiers: []), .navigate(.left))
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_RightArrow), modifiers: []), .navigate(.right))
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_UpArrow), modifiers: []), .navigate(.up))
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_DownArrow), modifiers: []), .navigate(.down))
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Return), modifiers: []), .confirm)
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Escape), modifiers: []), .cancel)
    }

    func testModifierReleaseCommitsAndStateReset() {
        let hk = HotkeyManager()
        hk.updateBindings([binding(Self.commandTab)])

        // Opening press anchors the session on Command and swallows the trigger.
        let open = hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.command])
        guard case .activateOrCycle(false, let requiredMods) = open else {
            return XCTFail("expected an activation decision")
        }
        hk.applySessionState(onKeyDown: UInt16(kVK_Tab), decision: open)
        hk.isSwitcherActive = true
        XCTAssertEqual(hk.activeTriggerModifiers, requiredMods)
        XCTAssertTrue(hk.swallowedKeyCodes.contains(UInt16(kVK_Tab)))

        // Holding Command keeps the session alive; releasing it exactly once commits.
        XCTAssertFalse(hk.flagsChangedReleasesSession(modifiers: [.command]))
        XCTAssertTrue(hk.flagsChangedReleasesSession(modifiers: []))

        // Released trigger key is swallowed; unrelated keys are not.
        XCTAssertEqual(hk.keyUpDecision(keyCode: UInt16(kVK_Tab)), .swallow)
        XCTAssertEqual(hk.keyUpDecision(keyCode: UInt16(kVK_ANSI_A)), .passThrough)
    }

    func testEscapeCancellationDoesNotTriggerStaleCommit() {
        let hk = HotkeyManager()
        hk.updateBindings([binding(Self.commandTab)])

        let open = hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.command])
        hk.applySessionState(onKeyDown: UInt16(kVK_Tab), decision: open)
        hk.isSwitcherActive = true

        // Escape cancels the visible session.
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Escape), modifiers: []), .cancel)

        // Closing the panel clears the anchored modifier state.
        hk.isSwitcherActive = false
        XCTAssertNil(hk.activeTriggerModifiers)

        // Releasing Command afterwards must not fire an activation/commit.
        XCTAssertFalse(hk.flagsChangedReleasesSession(modifiers: []))
    }

    // MARK: - Ignore List Filtering & Persistence

    func testIgnoreListFilteringAndPersistence() {
        let suiteName = "WindowSwitcherIgnore.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(defaults: defaults, legacyJSONURL: URL(fileURLWithPath: "/nonexistent/settings.json"))
        store.addIgnoredBundleID("com.apple.Safari")

        // Persists across relaunch
        let reloaded = SettingsStore(defaults: defaults, legacyJSONURL: URL(fileURLWithPath: "/nonexistent/settings.json"))
        XCTAssertEqual(reloaded.settings.ignoredBundleIdentifiers, ["com.apple.Safari"])

        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", bundleID: "com.apple.Safari", title: "Web", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", bundleID: "com.apple.dt.Xcode", title: "Code", rank: 1)

        let filtered = WindowFilter.filter([w1, w2], ignoredBundleIdentifiers: reloaded.settings.ignoredBundleIdentifiers)
        XCTAssertEqual(filtered.map(\.key), [w2.key])

        reloaded.removeIgnoredBundleID("com.apple.Safari")
        let restored = WindowFilter.filter([w1, w2], ignoredBundleIdentifiers: reloaded.settings.ignoredBundleIdentifiers)
        XCTAssertEqual(restored.map(\.key), [w1.key, w2.key])
    }

    func testActiveDisplayScopeFiltering() {
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "D1", displayID: 100, rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "D2", displayID: 200, rank: 1)

        let all = WindowFilter.filter([w1, w2], ignoredBundleIdentifiers: [], scope: .allDisplays, activeDisplayID: 100)
        XCTAssertEqual(all.count, 2)

        let activeOnly = WindowFilter.filter([w1, w2], ignoredBundleIdentifiers: [], scope: .activeDisplay, activeDisplayID: 100)
        XCTAssertEqual(activeOnly.map(\.key), [w1.key])
    }

    // MARK: - Sorting (All 5 Sort Orders)

    func testAllSortOrdersGroupedAndFlat() {
        let t1 = Date(timeIntervalSince1970: 1000) // oldest
        let t2 = Date(timeIntervalSince1970: 2000) // middle
        let t3 = Date(timeIntervalSince1970: 3000) // newest

        // MRU order: Beta (w1, rank 0), Alpha (w2, rank 1), Beta (w3, rank 2), Gamma (w4, rank 3)
        let w1 = makeWindow(pid: 2, wid: 10, app: "Beta", launchDate: t2, title: "B-Recent", rank: 0)
        let w2 = makeWindow(pid: 1, wid: 20, app: "Alpha", launchDate: t3, title: "A-1", rank: 1)
        let w3 = makeWindow(pid: 2, wid: 11, app: "Beta", launchDate: t2, title: "B-Older", rank: 2)
        let w4 = makeWindow(pid: 3, wid: 30, app: "Gamma", launchDate: t1, title: "G-1", rank: 3)
        let windows = [w1, w2, w3, w4]

        // 1. Last used
        let lastUsedCols = WindowSorter.columns(from: windows, sortOrder: .lastUsed)
        XCTAssertEqual(lastUsedCols.map(\.appName), ["Beta", "Alpha", "Gamma"])
        XCTAssertEqual(lastUsedCols[0].windows.map(\.title), ["B-Recent", "B-Older"])
        XCTAssertEqual(WindowSorter.flatWindows(from: windows, sortOrder: .lastUsed).map(\.key), [w1.key, w2.key, w3.key, w4.key])

        // 2. Launch order, newest first (Alpha t3, Beta t2, Gamma t1)
        let newestCols = WindowSorter.columns(from: windows, sortOrder: .launchOrderNewestFirst)
        XCTAssertEqual(newestCols.map(\.appName), ["Alpha", "Beta", "Gamma"])
        XCTAssertEqual(newestCols[1].windows.map(\.title), ["B-Recent", "B-Older"])
        XCTAssertEqual(WindowSorter.flatWindows(from: windows, sortOrder: .launchOrderNewestFirst).map(\.key), [w2.key, w1.key, w3.key, w4.key])

        // 3. Launch order, oldest first (Gamma t1, Beta t2, Alpha t3)
        let oldestCols = WindowSorter.columns(from: windows, sortOrder: .launchOrderOldestFirst)
        XCTAssertEqual(oldestCols.map(\.appName), ["Gamma", "Beta", "Alpha"])
        XCTAssertEqual(WindowSorter.flatWindows(from: windows, sortOrder: .launchOrderOldestFirst).map(\.key), [w4.key, w1.key, w3.key, w2.key])

        // 4. App name A to Z (Alpha, Beta, Gamma)
        let azCols = WindowSorter.columns(from: windows, sortOrder: .appNameAscending)
        XCTAssertEqual(azCols.map(\.appName), ["Alpha", "Beta", "Gamma"])
        XCTAssertEqual(WindowSorter.flatWindows(from: windows, sortOrder: .appNameAscending).map(\.key), [w2.key, w1.key, w3.key, w4.key])

        // 5. App name Z to A (Gamma, Beta, Alpha)
        let zaCols = WindowSorter.columns(from: windows, sortOrder: .appNameDescending)
        XCTAssertEqual(zaCols.map(\.appName), ["Gamma", "Beta", "Alpha"])
        XCTAssertEqual(WindowSorter.flatWindows(from: windows, sortOrder: .appNameDescending).map(\.key), [w4.key, w1.key, w3.key, w2.key])
    }

    // MARK: - Layout Wrapping & Navigation

    func testLayoutWrappingAndRowNavigation() {
        // 12 apps open on a 1000pt wide panel
        let windows = (0..<12).map { idx in
            makeWindow(pid: pid_t(idx + 1), wid: CGWindowID(idx + 100), app: "App\(idx)", title: "Win\(idx)", rank: idx)
        }

        let maxPanelWidth: CGFloat = 1000
        let flatPerRow = SwitcherLayoutGeometry.flatItemsPerRow(maxPanelWidth: maxPanelWidth)
        XCTAssertGreaterThan(flatPerRow, 1)
        XCTAssertLessThan(flatPerRow, 12)

        let flatRows = SwitcherLayoutGeometry.chunk(windows, perRow: flatPerRow)
        XCTAssertGreaterThan(flatRows.count, 1)
        XCTAssertEqual(flatRows.flatMap { $0 }.count, 12)

        // Verify each row's width fits within maxPanelWidth
        for row in flatRows {
            let rowWidth = CGFloat(row.count) * SwitcherLayoutGeometry.flatTileWidth
                + CGFloat(max(0, row.count - 1)) * SwitcherLayoutGeometry.flatSpacing
                + SwitcherLayoutGeometry.panelPadding * 2
            XCTAssertLessThanOrEqual(rowWidth, maxPanelWidth)
        }

        // Flat Down moves from row 0 col 0 (index 0) to row 1 col 0 (index flatPerRow)
        let downKey = SwitcherNavigation.moveVertical(
            current: windows[0].key,
            windows: windows,
            groupByApp: false,
            down: true,
            flatItemsPerRow: flatPerRow
        )
        XCTAssertEqual(downKey, windows[flatPerRow].key)

        // Flat Up from row 1 col 0 returns to row 0 col 0
        let upKey = SwitcherNavigation.moveVertical(
            current: downKey,
            windows: windows,
            groupByApp: false,
            down: false,
            flatItemsPerRow: flatPerRow
        )
        XCTAssertEqual(upKey, windows[0].key)

        // Grouped wrapping with 12 columns
        let cols = WindowSorter.columns(from: windows)
        let colsPerRow = SwitcherLayoutGeometry.groupedColumnsPerRow(maxPanelWidth: maxPanelWidth)
        let groupedRows = SwitcherLayoutGeometry.chunk(cols, perRow: colsPerRow)
        XCTAssertGreaterThan(groupedRows.count, 1)
        for row in groupedRows {
            let rowWidth = CGFloat(row.count) * SwitcherLayoutGeometry.groupedColumnWidth
                + CGFloat(max(0, row.count - 1)) * SwitcherLayoutGeometry.groupedSpacing
                + SwitcherLayoutGeometry.panelPadding * 2
            XCTAssertLessThanOrEqual(rowWidth, maxPanelWidth)
        }
    }

    func testFlatAndGroupedNavigationPreserved() {
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "S1", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "X1", rank: 1)
        let w3 = makeWindow(pid: 1, wid: 11, app: "Safari", title: "S2", rank: 2)
        let w4 = makeWindow(pid: 3, wid: 30, app: "Finder", title: "F1", rank: 3)
        let windows = [w1, w2, w3, w4]

        // Flat horizontal
        XCTAssertEqual(SwitcherNavigation.initialSelection(windows: windows, groupByApp: false), w2.key)
        XCTAssertEqual(SwitcherNavigation.moveHorizontal(current: w2.key, windows: windows, groupByApp: false, forward: true), w3.key)

        // Grouped horizontal & within-stack vertical
        XCTAssertEqual(SwitcherNavigation.initialSelection(windows: windows, groupByApp: true), w2.key)
        let col3 = SwitcherNavigation.moveHorizontal(current: w2.key, windows: windows, groupByApp: true, forward: true)
        XCTAssertEqual(col3, w4.key)
        let backToCol1 = SwitcherNavigation.moveHorizontal(current: col3, windows: windows, groupByApp: true, forward: true)
        XCTAssertEqual(backToCol1, w1.key)
        let downInStack = SwitcherNavigation.moveVertical(current: backToCol1, windows: windows, groupByApp: true, down: true)
        XCTAssertEqual(downInStack, w3.key)
    }
}
