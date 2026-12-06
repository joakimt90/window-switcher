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
        rank: Int,
        isHidden: Bool = false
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
            isHidden: isHidden,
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
        XCTAssertEqual(initial.settings.panelBackground, .frosted)

        initial.settings.panelSize = .large
        initial.settings.appearance = .dark
        initial.settings.panelBackground = .semiTransparent
        let restored = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        XCTAssertEqual(restored.settings.panelSize, .large)
        XCTAssertEqual(restored.settings.appearance, .dark)
        XCTAssertEqual(restored.settings.panelBackground, .semiTransparent)

        restored.settings.panelBackground = .transparent
        let transparentRestored = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        XCTAssertEqual(transparentRestored.settings.panelBackground, .transparent)

        var payload = try XCTUnwrap(defaults.data(forKey: "WindowSwitcher.settings.v2"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        json["panelSize"] = "unrecognized"
        json["appearance"] = "unrecognized"
        json["panelBackground"] = "unrecognized"
        payload = try JSONSerialization.data(withJSONObject: json)
        defaults.set(payload, forKey: "WindowSwitcher.settings.v2")
        let recovered = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        XCTAssertEqual(recovered.settings.panelSize, .medium)
        XCTAssertEqual(recovered.settings.appearance, .system)
        XCTAssertEqual(recovered.settings.panelBackground, .frosted)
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

    // MARK: - Batch A: Coverage & Reliability

    func testWindowStateFlagsDefaultToFalseAndCarryThrough() {
        let base = makeWindow(pid: 9, wid: 90, app: "Notes", title: "N", rank: 0)
        XCTAssertFalse(base.isHidden)
        XCTAssertFalse(base.isFullScreen)
        XCTAssertFalse(base.isAppOnly)

        let hidden = WindowItem(
            key: base.key, pid: base.pid, appName: base.appName, bundleIdentifier: base.bundleIdentifier,
            appIcon: nil, title: "N", windowID: 90, displayID: 1, isMinimized: false,
            isHidden: true, isFullScreen: true, mruRank: 0, axElement: nil
        )
        XCTAssertTrue(hidden.isHidden)
        XCTAssertTrue(hidden.isFullScreen)
    }

    func testAppScopeFilteringAllCurrentOther() {
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "S1", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "X1", rank: 1)
        let w3 = makeWindow(pid: 1, wid: 11, app: "Safari", title: "S2", rank: 2)
        let windows = [w1, w2, w3]
        let frontPID: pid_t = 1

        let all = WindowFilter.filter(windows, ignoredBundleIdentifiers: [], appScope: .all, frontmostPID: frontPID)
        XCTAssertEqual(Set(all.map(\.key)), Set(windows.map(\.key)))

        let current = WindowFilter.filter(windows, ignoredBundleIdentifiers: [], appScope: .currentApp, frontmostPID: frontPID)
        XCTAssertEqual(current.map(\.key), [w1.key, w3.key])

        let other = WindowFilter.filter(windows, ignoredBundleIdentifiers: [], appScope: .otherApps, frontmostPID: frontPID)
        XCTAssertEqual(other.map(\.key), [w2.key])

        // No known frontmost app: every scope degrades to the unfiltered set.
        let degraded = WindowFilter.filter(windows, ignoredBundleIdentifiers: [], appScope: .currentApp, frontmostPID: nil)
        XCTAssertEqual(degraded.count, 3)
    }

    func testWindowlessAppOnlyEntriesAreDistinctAndDeduplicated() {
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "S1", rank: 0)
        let apps: [SwitcherCoverage.WindowlessAppCandidate] = [
            .init(pid: 1, appName: "Safari", bundleIdentifier: "com.apple.Safari", launchDate: nil, appIcon: nil),
            .init(pid: 2, appName: "Calculator", bundleIdentifier: "com.apple.calculator", launchDate: nil, appIcon: nil),
            .init(pid: 3, appName: "Stocks", bundleIdentifier: "com.apple.stocks", launchDate: nil, appIcon: nil),
            .init(pid: 3, appName: "Stocks", bundleIdentifier: "com.apple.stocks", launchDate: nil, appIcon: nil)
        ]

        let entries = SwitcherCoverage.appOnlyEntries(apps: apps, windows: [w1])
        XCTAssertEqual(entries.count, 2) // Safari has windows; Stocks duplicate is collapsed
        XCTAssertTrue(entries.allSatisfy(\.isAppOnly))
        XCTAssertTrue(entries.allSatisfy { $0.windowID == 0 })
        XCTAssertTrue(entries.allSatisfy { $0.axElement == nil })
        XCTAssertEqual(entries.map(\.appName).sorted(), ["Calculator", "Stocks"])

        let withIgnore = SwitcherCoverage.appOnlyEntries(
            apps: apps, windows: [w1],
            ignoredBundleIdentifiers: ["com.apple.calculator"]
        )
        XCTAssertEqual(withIgnore.map(\.appName), ["Stocks"])
    }

    func testMinimizedPlacementMovesSuspendedWindowsToEnd() {
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "S1", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "X1", rank: 1)
        let w3 = makeWindow(pid: 3, wid: 30, app: "Finder", title: "F1", rank: 2)
        let hidden = WindowItem(
            key: WindowKey(pid: 4, windowID: 40), pid: 4, appName: "Mail", bundleIdentifier: "com.apple.mail",
            appIcon: nil, title: "M", windowID: 40, displayID: 1, isMinimized: false,
            isHidden: true, mruRank: 3, axElement: nil
        )
        let windows = [w1, w2, w3, hidden]

        XCTAssertEqual(WindowSorter.applyMinimizedPlacement(windows, placement: .natural), windows)

        let moved = WindowSorter.applyMinimizedPlacement(windows, placement: .moveToEnd)
        XCTAssertEqual(moved.map(\.key), [w1.key, w2.key, w3.key, hidden.key])
        XCTAssertFalse(moved[0].isHidden)
        XCTAssertTrue(moved.last!.isHidden)
    }

    func testStaleSelectionFallsBackAndSanitizes() {
        let vm = SwitcherViewModel()
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "S1", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "X1", rank: 1)
        let w3 = makeWindow(pid: 3, wid: 30, app: "Finder", title: "F1", rank: 2)
        vm.load(windows: [w1, w2, w3], settings: .default, backward: false)
        vm.selectedKey = w3.key
        XCTAssertEqual(vm.selectedWindow?.key, w3.key)

        // w3 closes mid-session: the dead key must yield a valid fallback, then sanitize away.
        vm.windows = [w1, w2]
        XCTAssertEqual(vm.selectedWindow?.key, w1.key) // safe fallback, not a dead reference

        vm.sanitizeSelection()
        XCTAssertEqual(vm.selectedKey, w1.key)
        XCTAssertEqual(vm.selectedWindow?.key, w1.key)

        // Valid selection survives a refresh untouched.
        vm.selectedKey = w2.key
        vm.windows = [w2, w1]
        vm.sanitizeSelection()
        XCTAssertEqual(vm.selectedKey, w2.key)
    }

    // MARK: - Batch B: Presentation

    func testPresentationModeMigratesFromSavedGroupByApp() throws {
        // Saved settings without a presentationMode field map truthfully:
        // grouped → groupedWindows, ungrouped → windowGrid.
        func decode(_ json: String) throws -> SwitcherSettings {
            let data = try XCTUnwrap(json.data(using: .utf8))
            return try JSONDecoder().decode(SwitcherSettings.self, from: data)
        }

        let grouped = try decode(#"{"groupByApp": true}"#)
        XCTAssertEqual(grouped.presentationMode, .groupedWindows)
        let ungrouped = try decode(#"{"groupByApp": false}"#)
        XCTAssertEqual(ungrouped.presentationMode, .windowGrid)

        // Explicit mode values round-trip; unknown values fall back to the default.
        let explicit = try decode(#"{"presentationMode": "titles"}"#)
        XCTAssertEqual(explicit.presentationMode, .titles)
        let thumbnails = try decode(#"{"presentationMode": "thumbnails"}"#)
        XCTAssertEqual(thumbnails.presentationMode, .thumbnails)
        XCTAssertFalse(thumbnails.presentationMode.usesGroupedColumns)
        let unknown = try decode(#"{"presentationMode": "hologram"}"#)
        XCTAssertEqual(unknown.presentationMode, .groupedWindows)
    }

    func testThumbnailModeKeepsGridNavigationAndFitsWiderTiles() {
        let width: CGFloat = 700
        let iconColumns = SwitcherLayoutGeometry.flatItemsPerRow(maxPanelWidth: width)
        let thumbnailColumns = SwitcherLayoutGeometry.flatItemsPerRow(maxPanelWidth: width, thumbnails: true)
        XCTAssertLessThan(thumbnailColumns, iconColumns)

        var settings = SwitcherSettings.default
        settings.presentationMode = .thumbnails
        let first = makeWindow(pid: 1, wid: 10, app: "Safari", title: "First", rank: 0)
        let second = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "Second", rank: 1)
        let vm = SwitcherViewModel()
        vm.load(windows: [first, second], settings: settings, backward: false)
        vm.updateLayoutBounds(maxPanelWidth: width)
        XCTAssertEqual(vm.flatItemsPerRow, thumbnailColumns)
        XCTAssertEqual(vm.selectedWindow?.key, second.key)
        vm.navigate(.right)
        XCTAssertEqual(vm.selectedWindow?.key, first.key)
        XCTAssertTrue(vm.thumbnails.isEmpty)
    }

    func testThumbnailCapturePrioritizesSelectionAndBoundsInitialWork() {
        let windows = (0..<25).map { index in
            makeWindow(
                pid: pid_t(index + 1), wid: CGWindowID(index + 1),
                app: "App", title: "Window \(index)", rank: index
            )
        }
        let candidates = ThumbnailCapture.initialCandidates(
            from: windows, selectedKey: windows[20].key
        )
        XCTAssertEqual(candidates.count, 8)
        XCTAssertEqual(candidates.first?.key, windows[20].key)
        XCTAssertEqual(candidates.dropFirst().map(\.key), Array(windows.prefix(7)).map(\.key))
        XCTAssertEqual(ThumbnailCapture.initialCandidates(from: windows, selectedKey: nil, limit: 0).count, 0)
    }

    func testAutoPanelSizeAdaptsToWindowCount() {
        XCTAssertEqual(SwitcherPanelSize.auto.scale(windowCount: 4), 1.15)
        XCTAssertEqual(SwitcherPanelSize.auto.scale(windowCount: 12), 1.0)
        XCTAssertEqual(SwitcherPanelSize.auto.scale(windowCount: 40), 0.85)
        // Explicit sizes ignore the count.
        XCTAssertEqual(SwitcherPanelSize.large.scale(windowCount: 40), 1.15)
        XCTAssertEqual(SwitcherPanelSize.small.scale(windowCount: 2), 0.85)
    }

    func testIconsModeNavigationAcrossApps() {
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "S1", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "X1", rank: 1)
        let w3 = makeWindow(pid: 1, wid: 11, app: "Safari", title: "S2", rank: 2)
        let w4 = makeWindow(pid: 3, wid: 30, app: "Finder", title: "F1", rank: 3)
        let cols = WindowSorter.columns(from: [w1, w2, w3, w4], sortOrder: .lastUsed)
        XCTAssertEqual(cols.map(\.appName), ["Safari", "Xcode", "Finder"])

        // Initial icons selection: second app's most recent window.
        XCTAssertEqual(SwitcherNavigation.initialIconsSelection(columns: cols), w2.key)

        // Forward wraps Xcode → Finder; backward wraps Xcode → Safari (most recent window).
        XCTAssertEqual(SwitcherNavigation.moveApp(current: w2.key, columns: cols, forward: true), w4.key)
        XCTAssertEqual(SwitcherNavigation.moveApp(current: w2.key, columns: cols, forward: false), w1.key)

        // ViewModel dispatch: icons mode walks apps on Tab and windows on Down.
        let vm = SwitcherViewModel()
        var settings = SwitcherSettings.default
        settings.presentationMode = .applicationIcons
        vm.load(windows: [w1, w2, w3, w4], settings: settings, backward: false)
        XCTAssertEqual(vm.selectedKey, w2.key)
        vm.navigate(.tabForward)
        XCTAssertEqual(vm.selectedKey, w4.key)
        vm.navigate(.down) // within Finder: wraps back to its first (only) window
        XCTAssertEqual(vm.selectedKey, w4.key)
        vm.navigate(.tabBackward) // Finder → Xcode
        XCTAssertEqual(vm.selectedKey, w2.key)
    }

    func testTitlesModeUsesCompactListNavigation() {
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "S1", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "X1", rank: 1)
        let w3 = makeWindow(pid: 3, wid: 30, app: "Finder", title: "F1", rank: 2)

        let vm = SwitcherViewModel()
        var settings = SwitcherSettings.default
        settings.presentationMode = .titles
        vm.load(windows: [w1, w2, w3], settings: settings, backward: false)
        XCTAssertEqual(vm.selectedKey, w2.key) // second list row

        vm.navigate(.down)
        XCTAssertEqual(vm.selectedKey, w3.key)
        vm.navigate(.right)
        XCTAssertEqual(vm.selectedKey, w1.key) // wraps to top
        vm.navigate(.up)
        XCTAssertEqual(vm.selectedKey, w3.key) // wraps to bottom
        vm.navigate(.tabBackward) // bottom → middle
        XCTAssertEqual(vm.selectedKey, w2.key)

        XCTAssertEqual(vm.titleEntries.map(\.key), [w1.key, w2.key, w3.key])
    }

    // MARK: - Batch C: Trigger Profiles

    private let cmdTabCombo = KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command])

    func testTriggerProfileMigrationPreservesSavedBehavior() {
        var settings = SwitcherSettings.default
        settings.shortcutSlot1 = ShortcutBinding(trigger: .keyCombo(cmdTabCombo), action: .showSwitcher)
        settings.shortcutSlot2 = nil
        settings.trackpadGesture = .threeFingerVertical

        let profiles = settings.resolvedTriggerProfiles
        XCTAssertEqual(profiles.count, 2)
        XCTAssertEqual(profiles[0].name, "Shortcut 1")
        XCTAssertEqual(profiles[0].trigger, .keyboard(cmdTabCombo))
        XCTAssertEqual(profiles[1].trigger, .gesture(.threeFingerVertical))
        // No overrides: migrated profiles must behave exactly like the globals.
        XCTAssertFalse(profiles.contains { $0.presentationOverride != nil || $0.sizeOverride != nil })
        XCTAssertEqual(settings.activeKeyboardBindings.map { $0.keyCombo }, [cmdTabCombo])
        XCTAssertEqual(settings.activeGestureProfile?.trigger, .gesture(.threeFingerVertical))

        // Disabled slot 2 produces no profile; disabled gesture produces no gesture profile.
        var bare = SwitcherSettings.default
        XCTAssertEqual(bare.resolvedTriggerProfiles.count, 1) // default ⌥Tab slot
        bare.trackpadGesture = .disabled
        XCTAssertNil(bare.activeGestureProfile)
    }

    func testTriggerProfileValidatorRejectsConflicts() {
        let p1 = TriggerProfile(name: "One", trigger: .keyboard(cmdTabCombo))
        let p2 = TriggerProfile(name: "Two", trigger: .keyboard(cmdTabCombo))
        let shiftVariant = TriggerProfile(name: "Shift", trigger: .keyboard(KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command, .shift])))
        let disabled = TriggerProfile(name: "Off", isEnabled: false, trigger: .keyboard(cmdTabCombo))
        let g3 = TriggerProfile(name: "G3", trigger: .gesture(.threeFingerVertical))
        let g3b = TriggerProfile(name: "G3b", trigger: .gesture(.threeFingerVertical))

        let bothEnabled = TriggerProfileValidator.issues(in: [p1, p2])
        XCTAssertEqual(bothEnabled[p1.id], .duplicateBinding)
        XCTAssertEqual(bothEnabled[p2.id], .duplicateBinding)

        // Shift variants share the binding (Shift = reverse modifier).
        let shiftPair = TriggerProfileValidator.issues(in: [p1, shiftVariant])
        XCTAssertEqual(shiftPair[p1.id], .duplicateBinding)

        // Disabled duplicates are harmless.
        let withDisabled = TriggerProfileValidator.issues(in: [p1, disabled])
        XCTAssertNil(withDisabled[p1.id])
        XCTAssertNil(withDisabled[disabled.id])

        // Nine keyboard profiles are fine; ten are not.
        var nine = (0..<9).map { idx in
            TriggerProfile(name: "K\(idx)", trigger: .keyboard(KeyCombo(keyCode: UInt16(kVK_ANSI_A) + UInt16(idx), modifiers: [.command, .option])))
        }
        XCTAssertNil(TriggerProfileValidator.issues(in: nine)[nine[0].id])
        nine.append(TriggerProfile(name: "Overflow", trigger: .keyboard(KeyCombo(keyCode: UInt16(kVK_ANSI_Z), modifiers: [.command, .control, .option]))))
        let overflow = TriggerProfileValidator.issues(in: nine)
        XCTAssertEqual(overflow.count, 10)
        XCTAssertEqual(overflow[nine.last!.id], .tooManyKeyboardProfiles)

        // Duplicate enabled gestures are ambiguous.
        let gestures = TriggerProfileValidator.issues(in: [g3, g3b])
        XCTAssertEqual(gestures[g3b.id], .ambiguousGesture)
    }

    func testProfileOverridesApplyToSessionSettings() {
        var global = SwitcherSettings.default
        global.presentationMode = .groupedWindows
        global.panelSize = .large
        global.appearance = .light
        global.modifierReleaseBehavior = .switchToSelected
        global.hoverSelectionEnabled = true
        global.showMinimized = true

        let profile = TriggerProfile(
            name: "Titles in current app",
            trigger: .keyboard(cmdTabCombo),
            appScope: .currentApp,
            displayScope: .activeDisplay,
            showMinimized: false,
            presentationOverride: .titles,
            sizeOverride: .small,
            themeOverride: .dark,
            releaseBehaviorOverride: .keepPanelOpen,
            hoverSelectOverride: false
        )

        let session = profile.resolveSessionSettings(global: global)
        XCTAssertEqual(session.displayScope, .activeDisplay)
        XCTAssertFalse(session.showMinimized)
        XCTAssertEqual(session.presentationMode, .titles)
        XCTAssertEqual(session.panelSize, .small)
        XCTAssertEqual(session.appearance, .dark)
        XCTAssertEqual(session.modifierReleaseBehavior, .keepPanelOpen)
        XCTAssertFalse(session.hoverSelectionEnabled)
        XCTAssertEqual(session.groupByApp, false) // titles mode is not grouped

        // Unset overrides inherit the globals.
        let plain = TriggerProfile(name: "Plain", trigger: .keyboard(cmdTabCombo))
        let inherited = plain.resolveSessionSettings(global: global)
        XCTAssertEqual(inherited.presentationMode, .groupedWindows)
        XCTAssertEqual(inherited.panelSize, .large)
        XCTAssertEqual(inherited.appearance, .light)
        XCTAssertTrue(inherited.hoverSelectionEnabled)
    }

    func testForegroundExceptionSuppressesTriggerPassthrough() {
        let hk = HotkeyManager()
        hk.updateBindings([binding(cmdTabCombo)])

        // No suppression: ⌘Tab activates the session (existing behaviour).
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.command], triggerSuppressed: false),
            .activateOrCycle(backward: false, requiredModifiers: [.command])
        )
        // Foreground exception (e.g. inside a VM): the combo passes through natively.
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_Tab), modifiers: [.command], triggerSuppressed: true),
            .passThrough
        )
    }

    func testSettingsRoundTripTriggerProfiles() throws {
        let suiteName = "WindowSwitcherProfiles.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let missingLegacy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        let store = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        let profile = TriggerProfile(
            name: "Titles",
            trigger: .keyboard(cmdTabCombo),
            appScope: .currentApp,
            presentationOverride: .titles
        )
        let gesture = TriggerProfile(name: "Gesture", trigger: .gesture(.fourFingerVertical))
        store.settings.triggerProfiles = [profile, gesture]

        let restored = SettingsStore(defaults: defaults, legacyJSONURL: missingLegacy)
        XCTAssertEqual(restored.settings.triggerProfiles, [profile, gesture])
        XCTAssertEqual(restored.settings.activeKeyboardBindings.map { $0.keyCombo }, [cmdTabCombo])
    }

    // MARK: - Batch D: Actions & Search

    func testWindowActionDefaultBindingsAndLabels() {
        let bindings = WindowAction.defaultBindings
        XCTAssertEqual(bindings[.close], UInt16(kVK_ANSI_W))
        XCTAssertEqual(bindings[.minimizeRestore], UInt16(kVK_ANSI_M))
        XCTAssertEqual(bindings[.toggleFullScreen], UInt16(kVK_ANSI_F))
        XCTAssertEqual(bindings[.quitApp], UInt16(kVK_ANSI_Q))
        XCTAssertEqual(bindings[.hideUnhide], UInt16(kVK_ANSI_H))
        XCTAssertEqual(Set(WindowAction.allCases.map(\.label)).count, WindowAction.allCases.count)
    }

    func testSessionActionKeysFireOnlyWhenSearchDisabled() {
        let hk = HotkeyManager()
        hk.isSwitcherActive = true

        // Search on: the W key types into the search, never triggers the action.
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_W), modifiers: [], searchEnabled: true, actionKeys: WindowAction.defaultBindings, isPrintableCharacter: true),
            .searchInsert
        )

        // Search off: the configured action key fires; other letters pass through
        // to the foreground app as before.
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_W), modifiers: [], searchEnabled: false, actionKeys: WindowAction.defaultBindings),
            .action(.close)
        )
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_A), modifiers: [], searchEnabled: false, actionKeys: WindowAction.defaultBindings),
            .passThrough
        )
    }

    func testSearchInsertBackspaceAndModifierGuard() {
        let hk = HotkeyManager()
        hk.isSwitcherActive = true

        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_S), modifiers: [], searchEnabled: true, isPrintableCharacter: true),
            .searchInsert
        )
        // Modifier'd keys never insert (command shortcuts stay intact).
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_S), modifiers: [.command], searchEnabled: true, isPrintableCharacter: true),
            .passThrough
        )
        // Backspace deletes; with search off it passes through.
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Delete), modifiers: [], searchEnabled: true), .searchBackspace)
        XCTAssertEqual(hk.keyDownDecision(keyCode: UInt16(kVK_Delete), modifiers: [], searchEnabled: false), .passThrough)
    }

    func testSearchFilteringAndSelectionFollowsVisibleSet() {
        let vm = SwitcherViewModel()
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "Web", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "Code", rank: 1)
        vm.load(windows: [w1, w2], settings: .default, backward: false)
        vm.selectedKey = w2.key

        vm.setSearchQuery("saf")
        XCTAssertEqual(vm.searchFilteredWindows.map(\.key), [w1.key])
        XCTAssertEqual(vm.matchesSearch(w1), true)
        XCTAssertEqual(vm.matchesSearch(w2), false)
        // The filtered-out selection falls back to the visible set.
        XCTAssertEqual(vm.selectedWindow?.key, w1.key)

        vm.setSearchQuery("")
        XCTAssertEqual(vm.searchFilteredWindows.count, 2)
        vm.selectedKey = w1.key
        XCTAssertEqual(vm.selectedWindow?.key, w1.key)

        // App-name matching is case-insensitive.
        vm.setSearchQuery("XCODE")
        XCTAssertEqual(vm.searchFilteredWindows.map(\.key), [w2.key])
    }

    // MARK: - Batch D review fixes (D06 fix 1–5)

    /// Fix 1: grouped/grid navigation walks the visible, search-filtered set —
    /// a filtered-out window can never be selected by arrow/Tab movement.
    func testNavigateGroupedAndGridUseSearchFilteredResults() {
        let settings = { mode in
            var s = SwitcherSettings.default
            s.presentationMode = mode
            return s
        }
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "Alpha", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 20, app: "Xcode", title: "Beta", rank: 1)
        let w3 = makeWindow(pid: 3, wid: 30, app: "Terminal", title: "Gamma", rank: 2)

        for mode in [PresentationMode.groupedWindows, .windowGrid] {
            let vm = SwitcherViewModel()
            vm.load(windows: [w1, w2, w3], settings: settings(mode), backward: false)

            // Narrow to Xcode only: every navigation step must stay inside it.
            vm.setSearchQuery("xcode")
            XCTAssertEqual(vm.searchFilteredWindows.map(\.key), [w2.key])
            for _ in 0..<4 {
                vm.navigate(.right)
                vm.navigate(.tabForward)
                vm.navigate(.down)
                vm.navigate(.up)
                vm.navigate(.left)
                vm.navigate(.tabBackward)
                XCTAssertNotNil(vm.selectedKey)
                XCTAssertTrue(
                    vm.searchFilteredWindows.contains { $0.key == vm.selectedKey },
                    "\(mode): selection drifted outside the filtered set"
                )
            }
        }
    }

    /// Fix 1: navigating with zero results is a no-op, never a crash or stale selection.
    func testNavigateWithEmptySearchResultsIsNoOp() {
        let vm = SwitcherViewModel()
        let w1 = makeWindow(pid: 1, wid: 10, app: "Safari", title: "Alpha", rank: 0)
        var gridSettings = SwitcherSettings.default
        gridSettings.presentationMode = .windowGrid
        vm.load(windows: [w1], settings: gridSettings, backward: false)
        vm.setSearchQuery("zzz-no-match")
        for direction in [HotkeyManager.NavigationDirection.left, .right, .up, .down, .tabForward, .tabBackward] {
            vm.navigate(direction)
        }
        XCTAssertNil(vm.selectedWindow)
    }

    /// Fix 2: duplicate action keycodes are ambiguous and rejected in validation.
    func testActionBindingValidatorFlagsDuplicateKeycodes() {
        XCTAssertEqual(WindowActionBindingValidator.issues(in: WindowAction.defaultBindings), [:])

        var bindings = WindowAction.defaultBindings
        bindings[.quitApp] = UInt16(kVK_ANSI_W) // collides with close
        let issues = WindowActionBindingValidator.issues(in: bindings)
        XCTAssertEqual(issues[.close], .duplicateKeycode)
        XCTAssertEqual(issues[.quitApp], .duplicateKeycode)
        XCTAssertEqual(issues.count, 2)

        bindings[.close] = nil // resolve the conflict
        XCTAssertEqual(WindowActionBindingValidator.issues(in: bindings), [:])
    }

    /// Fix 3/5: supports() gates on real capability, not just element presence.
    func testSupportsRejectsAppOnlyAndDeadTargets() {
        let appOnly = makeWindow(pid: 42, wid: 0, app: "Ghost", title: "", rank: 0)
        XCTAssertFalse(Focuser.supports(.close, on: appOnly))
        XCTAssertFalse(Focuser.supports(.minimizeRestore, on: appOnly))
        XCTAssertFalse(Focuser.supports(.toggleFullScreen, on: appOnly))

        // No live process behind the item: app-level actions are unsupported.
        let deadPID = makeWindow(pid: 0, wid: 5, app: "Dead", title: "x", rank: 0)
        XCTAssertFalse(Focuser.supports(.quitApp, on: deadPID))
        XCTAssertFalse(Focuser.supports(.hideUnhide, on: deadPID))
    }

    /// Fix 4: a refresh re-applies the active profile's effective filter — a
    /// window excluded by the profile cannot reappear after an action.
    func testSessionFilterReappliesProfileScopeAfterAction() {
        var global = SwitcherSettings.default
        global.showHiddenWindows = true

        var profile = TriggerProfile(
            name: "Frontmost only",
            trigger: .keyboard(KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.command]))
        )
        profile.appScope = .currentApp
        profile.showHidden = false

        let front = makeWindow(pid: 100, wid: 10, app: "Front", title: "A", rank: 0)
        let hiddenOther = makeWindow(pid: 200, wid: 20, app: "Other", title: "B", rank: 1, isHidden: true)
        let otherApp = makeWindow(pid: 200, wid: 21, app: "Other2", title: "C", rank: 2)

        let visible = SessionFilter.apply(
            profile: profile,
            global: global,
            discovered: [front, hiddenOther, otherApp],
            activeDisplayID: nil,
            frontmostPID: 100
        )
        XCTAssertEqual(visible.map(\.key), [front.key])

        // Simulate the action refresh (e.g. close `front`): the previously
        // excluded windows must stay excluded.
        let afterAction = SessionFilter.apply(
            profile: profile,
            global: global,
            discovered: [hiddenOther, otherApp],
            activeDisplayID: nil,
            frontmostPID: 100
        )
        XCTAssertTrue(afterAction.isEmpty)

        // An app-level action may change macOS's frontmost PID. The session
        // still uses the PID captured when it opened.
        let afterFocusChanged = SessionFilter.apply(
            profile: profile,
            global: global,
            discovered: [front, hiddenOther, otherApp],
            activeDisplayID: nil,
            frontmostPID: 100
        )
        XCTAssertEqual(afterFocusChanged.map(\.key), [front.key])
        let wrongLivePID = SessionFilter.apply(
            profile: profile,
            global: global,
            discovered: [front, hiddenOther, otherApp],
            activeDisplayID: nil,
            frontmostPID: 200
        )
        XCTAssertEqual(wrongLivePID.map(\.key), [otherApp.key])

        profile.appScope = .otherApps
        let otherAppsAfterFocusChanged = SessionFilter.apply(
            profile: profile,
            global: global,
            discovered: [front, hiddenOther, otherApp],
            activeDisplayID: nil,
            frontmostPID: 100
        )
        XCTAssertEqual(otherAppsAfterFocusChanged.map(\.key), [otherApp.key])
    }

    // MARK: - WS-036 Fuzzy Search Ranking & Highlights

    func testFuzzyMatcherRankingAndIndices() {
        // Subsequence match across word boundaries
        let match = FuzzyMatcher.match(query: "kwb", in: "Katana Workbench")
        XCTAssertNotNil(match)
        XCTAssertEqual(match?.matchedIndices, [0, 7, 11])

        // Non-matching query returns nil
        XCTAssertNil(FuzzyMatcher.match(query: "xyz", in: "Katana Workbench"))

        // Prefix/word-boundary match outranks scattered match
        let tight = FuzzyMatcher.match(query: "ws", in: "WindowSwitcher")!
        let loose = FuzzyMatcher.match(query: "ws", in: "Awesome notes")!
        XCTAssertGreaterThan(tight.score, loose.score)

        // SwitcherViewModel preserves fuzzy rank order in orderedFlatWindows
        let vm = SwitcherViewModel()
        let wLoose = makeWindow(pid: 1, wid: 1, app: "Notes", title: "Awesome notes", rank: 0)
        let wTight = makeWindow(pid: 2, wid: 2, app: "WindowSwitcher", title: "WindowSwitcher", rank: 1)
        vm.load(windows: [wLoose, wTight], settings: .default, backward: false)
        vm.setSearchQuery("ws")
        XCTAssertEqual(vm.orderedFlatWindows.map(\.key), [wTight.key, wLoose.key])
    }

    // MARK: - WS-034 Quick-Jump (1–9) & Home/End Navigation

    func testQuickJumpAndHomeEndDecisions() {
        let hk = HotkeyManager()
        hk.isSwitcherActive = true
        hk.hasActiveSearchQuery = false

        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_Home), modifiers: [], searchEnabled: true),
            .navigate(.first)
        )
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_End), modifiers: [], searchEnabled: true),
            .navigate(.last)
        )
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_1), modifiers: [], searchEnabled: true, isPrintableCharacter: true),
            .navigate(.selectIndex(0))
        )
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_9), modifiers: [], searchEnabled: true, isPrintableCharacter: true),
            .navigate(.selectIndex(8))
        )
        // With Cmd held, digit passes through
        XCTAssertEqual(
            hk.keyDownDecision(keyCode: UInt16(kVK_ANSI_1), modifiers: [.command], searchEnabled: true, isPrintableCharacter: true),
            .passThrough
        )

        // When user is actively typing a search query, digits type into search
        XCTAssertEqual(
            hk.keyDownDecision(
                keyCode: UInt16(kVK_ANSI_3),
                modifiers: [],
                searchEnabled: true,
                hasActiveSearchQuery: true,
                isPrintableCharacter: true
            ),
            .searchInsert
        )
    }

    func testViewModelQuickJumpAndHomeEndAcrossModes() {
        let w1 = makeWindow(pid: 1, wid: 1, app: "App1", title: "First", rank: 0)
        let w2 = makeWindow(pid: 2, wid: 2, app: "App2", title: "Second", rank: 1)
        let w3 = makeWindow(pid: 3, wid: 3, app: "App3", title: "Third", rank: 2)

        for mode in PresentationMode.allCases {
            var settings = SwitcherSettings.default
            settings.presentationMode = mode
            let vm = SwitcherViewModel()
            vm.load(windows: [w1, w2, w3], settings: settings, backward: false)

            vm.navigate(.last)
            XCTAssertEqual(vm.selectedKey, w3.key, "mode \(mode) .last")

            vm.navigate(.first)
            XCTAssertEqual(vm.selectedKey, w1.key, "mode \(mode) .first")

            vm.navigate(.selectIndex(1))
            XCTAssertEqual(vm.selectedKey, w2.key, "mode \(mode) .selectIndex(1)")

            // Out-of-bounds index leaves selection unchanged
            vm.navigate(.selectIndex(8))
            XCTAssertEqual(vm.selectedKey, w2.key, "mode \(mode) out-of-bounds")
        }
    }

    // MARK: - WS-015 Secure Input Status Indicator

    func testSecureInputStatusText() {
        XCTAssertNil(AppDelegate.secureInputStatusText(enabled: false))
        let text = AppDelegate.secureInputStatusText(enabled: true)
        XCTAssertNotNil(text)
        XCTAssertTrue(text?.contains("Secure Input") == true)
    }
}
