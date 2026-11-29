import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Unique identifier for a tracked window across refreshes.
struct WindowKey: Hashable {
    let pid: pid_t
    let windowID: CGWindowID
}

/// Snapshot of a single open or minimized window (or an app-level entry with no eligible windows).
struct WindowItem: Identifiable {
    let key: WindowKey
    let pid: pid_t
    let appName: String
    let bundleIdentifier: String?
    let launchDate: Date?
    let appIcon: NSImage?
    let title: String
    let windowID: CGWindowID
    let displayID: CGDirectDisplayID
    let isMinimized: Bool
    let isHidden: Bool
    let isFullScreen: Bool
    let isAppOnly: Bool
    var mruRank: Int
    let axElement: AXUIElement?

    var id: WindowKey { key }

    init(
        key: WindowKey,
        pid: pid_t,
        appName: String,
        bundleIdentifier: String?,
        launchDate: Date? = nil,
        appIcon: NSImage?,
        title: String,
        windowID: CGWindowID,
        displayID: CGDirectDisplayID,
        isMinimized: Bool,
        isHidden: Bool = false,
        isFullScreen: Bool = false,
        isAppOnly: Bool = false,
        mruRank: Int,
        axElement: AXUIElement?
    ) {
        self.key = key
        self.pid = pid
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.launchDate = launchDate
        self.appIcon = appIcon
        self.title = title
        self.windowID = windowID
        self.displayID = displayID
        self.isMinimized = isMinimized
        self.isHidden = isHidden
        self.isFullScreen = isFullScreen
        self.isAppOnly = isAppOnly
        self.mruRank = mruRank
        self.axElement = axElement
    }
}

/// Window equality is keyed identity: the same pid + window ID is the same window.
extension WindowItem: Equatable {
    static func == (lhs: WindowItem, rhs: WindowItem) -> Bool {
        lhs.key == rhs.key
    }
}

/// A column of windows belonging to a single application in grouped mode.
struct AppColumn: Identifiable {
    let pid: pid_t
    let appName: String
    let bundleIdentifier: String?
    let launchDate: Date?
    let appIcon: NSImage?
    let windows: [WindowItem]
    let mruRank: Int

    var id: pid_t { pid }
}

/// Pure filtering helpers for ignore list, display scope and trigger-profile app scope.
enum WindowFilter {
    static func filter(
        _ windows: [WindowItem],
        ignoredBundleIdentifiers: [String],
        scope: DisplayScope = .allDisplays,
        activeDisplayID: CGDirectDisplayID? = nil,
        appScope: AppScope = .all,
        frontmostPID: pid_t? = nil,
        includeMinimized: Bool = true,
        includeHidden: Bool = true,
        includeFullscreen: Bool = true
    ) -> [WindowItem] {
        let ignoredSet = Set(ignoredBundleIdentifiers)
        return windows.filter { item in
            if let bid = item.bundleIdentifier, ignoredSet.contains(bid) {
                return false
            }
            if scope == .activeDisplay, let activeDisplayID, item.displayID != activeDisplayID {
                return false
            }
            if !includeMinimized && item.isMinimized {
                return false
            }
            if !includeHidden && item.isHidden {
                return false
            }
            if !includeFullscreen && item.isFullScreen {
                return false
            }
            switch appScope {
            case .all:
                break
            case .currentApp:
                if let frontmostPID, item.pid != frontmostPID { return false }
            case .otherApps:
                if let frontmostPID, item.pid == frontmostPID { return false }
            }
            return true
        }
    }
}

/// Pure session assembly shared by `beginSession` and action refreshes (D06 fix 4):
/// the active session's effective settings and profile scope are re-applied
/// verbatim, so a window action can never relax the filter and let excluded
/// windows reappear.
enum SessionFilter {
    static func apply(
        profile: TriggerProfile?,
        global: SwitcherSettings,
        discovered: [WindowItem],
        activeDisplayID: CGDirectDisplayID?,
        frontmostPID: pid_t?
    ) -> [WindowItem] {
        let settings = profile?.resolveSessionSettings(global: global) ?? global
        return WindowFilter.filter(
            discovered,
            ignoredBundleIdentifiers: settings.ignoredBundleIdentifiers,
            scope: settings.displayScope,
            activeDisplayID: settings.displayScope == .activeDisplay ? activeDisplayID : nil,
            appScope: profile?.appScope ?? .all,
            frontmostPID: frontmostPID,
            includeMinimized: settings.showMinimized,
            includeHidden: settings.showHiddenWindows,
            includeFullscreen: settings.showFullscreenWindows
        )
    }
}

/// Optional ordering rule that sinks minimized windows to the end of an ordered list
/// while preserving recent-use order inside each group. Implemented on WindowSorter below.

/// Builds distinct application-level entries for eligible regular apps that expose
/// no discoverable windows (A08). Entries are clearly marked with `isAppOnly` so
/// presentation and activation can treat them differently from real windows.
enum SwitcherCoverage {
    struct WindowlessAppCandidate: Equatable {
        let pid: pid_t
        let appName: String
        let bundleIdentifier: String?
        let launchDate: Date?
        let appIcon: NSImage?
    }

    static func appOnlyEntries(
        apps: [WindowlessAppCandidate],
        windows: [WindowItem],
        ignoredBundleIdentifiers: [String] = []
    ) -> [WindowItem] {
        let ignoredSet = Set(ignoredBundleIdentifiers)
        let pidsWithWindows = Set(windows.map(\.pid))
        var seenPIDs = Set(windows.map(\.pid))
        var entries: [WindowItem] = []
        for app in apps {
            guard !seenPIDs.contains(app.pid), !pidsWithWindows.contains(app.pid) else { continue }
            if let bid = app.bundleIdentifier, ignoredSet.contains(bid) { continue }
            seenPIDs.insert(app.pid)
            entries.append(
                WindowItem(
                    key: WindowKey(pid: app.pid, windowID: 0),
                    pid: app.pid,
                    appName: app.appName,
                    bundleIdentifier: app.bundleIdentifier,
                    launchDate: app.launchDate,
                    appIcon: app.appIcon,
                    title: app.appName,
                    windowID: 0,
                    displayID: 0,
                    isMinimized: false,
                    isAppOnly: true,
                    mruRank: Int.max,
                    axElement: nil
                )
            )
        }
        return entries
    }
}

/// Pure sorting helpers for both grouped columns and flat window lists.
enum WindowSorter {
    /// Sinks minimized and hidden windows to the end while preserving recent-use
    /// order inside each group (C07 move-to-end placement).
    static func applyMinimizedPlacement(_ windows: [WindowItem], placement: MinimizedPlacement) -> [WindowItem] {
        guard placement == .moveToEnd else { return windows }
        let normal = windows.filter { !$0.isMinimized && !$0.isHidden }
        let suspended = windows.filter { $0.isMinimized || $0.isHidden }
        return normal + suspended
    }

    static func columns(from windows: [WindowItem], sortOrder: AppSortOrder = .lastUsed) -> [AppColumn] {
        var grouped: [pid_t: [WindowItem]] = [:]
        for win in windows.sorted(by: { $0.mruRank < $1.mruRank }) {
            grouped[win.pid, default: []].append(win)
        }

        let cols: [AppColumn] = grouped.values.compactMap { appWindows in
            guard let first = appWindows.first else { return nil }
            return AppColumn(
                pid: first.pid,
                appName: first.appName,
                bundleIdentifier: first.bundleIdentifier,
                launchDate: first.launchDate,
                appIcon: first.appIcon,
                windows: appWindows, // Always ordered by last used inside a stack
                mruRank: first.mruRank
            )
        }

        return cols.sorted { lhs, rhs in
            compareApps(
                lhsName: lhs.appName,
                lhsLaunch: lhs.launchDate,
                lhsMRU: lhs.mruRank,
                rhsName: rhs.appName,
                rhsLaunch: rhs.launchDate,
                rhsMRU: rhs.mruRank,
                sortOrder: sortOrder
            )
        }
    }

    static func flatWindows(from windows: [WindowItem], sortOrder: AppSortOrder = .lastUsed) -> [WindowItem] {
        switch sortOrder {
        case .lastUsed:
            return windows.sorted { $0.mruRank < $1.mruRank }
        case .launchOrderNewestFirst, .launchOrderOldestFirst, .appNameAscending, .appNameDescending:
            return windows.sorted { lhs, rhs in
                compareApps(
                    lhsName: lhs.appName,
                    lhsLaunch: lhs.launchDate,
                    lhsMRU: lhs.mruRank,
                    rhsName: rhs.appName,
                    rhsLaunch: rhs.launchDate,
                    rhsMRU: rhs.mruRank,
                    sortOrder: sortOrder
                )
            }
        }
    }

    private static func compareApps(
        lhsName: String,
        lhsLaunch: Date?,
        lhsMRU: Int,
        rhsName: String,
        rhsLaunch: Date?,
        rhsMRU: Int,
        sortOrder: AppSortOrder
    ) -> Bool {
        switch sortOrder {
        case .lastUsed:
            return lhsMRU < rhsMRU

        case .launchOrderNewestFirst:
            let lDate = lhsLaunch ?? .distantPast
            let rDate = rhsLaunch ?? .distantPast
            if lDate != rDate { return lDate > rDate }
            return lhsMRU < rhsMRU

        case .launchOrderOldestFirst:
            let lDate = lhsLaunch ?? .distantFuture
            let rDate = rhsLaunch ?? .distantFuture
            if lDate != rDate { return lDate < rDate }
            return lhsMRU < rhsMRU

        case .appNameAscending:
            let cmp = lhsName.localizedCaseInsensitiveCompare(rhsName)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return lhsMRU < rhsMRU

        case .appNameDescending:
            let cmp = lhsName.localizedCaseInsensitiveCompare(rhsName)
            if cmp != .orderedSame { return cmp == .orderedDescending }
            return lhsMRU < rhsMRU
        }
    }
}

/// Shared layout geometry for wrapping tiles/columns into rows without clipping.
enum SwitcherLayoutGeometry {
    static let screenMargin: CGFloat = 24
    static let panelPadding: CGFloat = 14
    static let flatTileWidth: CGFloat = 156
    static let thumbnailTileWidth: CGFloat = 220
    static let flatSpacing: CGFloat = 10
    static let groupedColumnWidth: CGFloat = 220
    static let groupedSpacing: CGFloat = 12

    static func itemsPerRow(maxPanelWidth: CGFloat, itemWidth: CGFloat, spacing: CGFloat) -> Int {
        let contentWidth = max(itemWidth, maxPanelWidth - (panelPadding * 2) - 4)
        let count = Int(floor((contentWidth + spacing) / (itemWidth + spacing)))
        return max(1, count)
    }

    static func flatItemsPerRow(maxPanelWidth: CGFloat, scale: CGFloat = 1, thumbnails: Bool = false) -> Int {
        let tileWidth = thumbnails ? thumbnailTileWidth : flatTileWidth
        return itemsPerRow(maxPanelWidth: maxPanelWidth, itemWidth: tileWidth * scale, spacing: flatSpacing * scale)
    }

    static func groupedColumnsPerRow(maxPanelWidth: CGFloat, scale: CGFloat = 1) -> Int {
        itemsPerRow(maxPanelWidth: maxPanelWidth, itemWidth: groupedColumnWidth * scale, spacing: groupedSpacing * scale)
    }

    static func chunk<T>(_ items: [T], perRow: Int) -> [[T]] {
        let size = max(1, perRow)
        guard !items.isEmpty else { return [] }
        var rows: [[T]] = []
        var index = 0
        while index < items.count {
            let end = min(index + size, items.count)
            rows.append(Array(items[index..<end]))
            index = end
        }
        return rows
    }
}

/// Pure navigation & selection logic for both flat (wrapped grid) and grouped (wrapped columns) modes.
struct SwitcherNavigation {
    static func columns(from windows: [WindowItem], sortOrder: AppSortOrder = .lastUsed) -> [AppColumn] {
        WindowSorter.columns(from: windows, sortOrder: sortOrder)
    }

    /// Initial selection when opening the panel with a shortcut.
    /// Current window is index 0 in MRU, so the first press selects index 1 if available.
    static func initialSelection(
        windows: [WindowItem],
        groupByApp: Bool,
        sortOrder: AppSortOrder = .lastUsed
    ) -> WindowKey? {
        guard !windows.isEmpty else { return nil }
        if groupByApp {
            let cols = columns(from: windows, sortOrder: sortOrder)
            if cols.count >= 2 {
                return cols[1].windows.first?.key
            }
            if let firstCol = cols.first, firstCol.windows.count >= 2 {
                return firstCol.windows[1].key
            }
            return cols.first?.windows.first?.key
        } else {
            let ordered = WindowSorter.flatWindows(from: windows, sortOrder: sortOrder)
            return ordered.count >= 2 ? ordered[1].key : ordered[0].key
        }
    }

    /// Moves selection in reading order (left to right, then next row; wrapping at ends).
    static func moveHorizontal(
        current: WindowKey?,
        windows: [WindowItem],
        groupByApp: Bool,
        forward: Bool,
        sortOrder: AppSortOrder = .lastUsed
    ) -> WindowKey? {
        guard !windows.isEmpty else { return nil }

        if groupByApp {
            let cols = columns(from: windows, sortOrder: sortOrder)
            guard !cols.isEmpty else { return nil }
            let currentColIdx = cols.firstIndex { col in
                col.windows.contains(where: { $0.key == current })
            } ?? 0
            let delta = forward ? 1 : -1
            let nextIdx = (currentColIdx + delta + cols.count) % cols.count
            return cols[nextIdx].windows.first?.key
        } else {
            let ordered = WindowSorter.flatWindows(from: windows, sortOrder: sortOrder)
            let currentIdx = ordered.firstIndex(where: { $0.key == current }) ?? 0
            let delta = forward ? 1 : -1
            let nextIdx = (currentIdx + delta + ordered.count) % ordered.count
            return ordered[nextIdx].key
        }
    }

    /// Moves the app-level selection in Application Icons mode (B02) across columns,
    /// selecting each app's most recently focused window.
    static func moveApp(
        current: WindowKey?,
        columns: [AppColumn],
        forward: Bool
    ) -> WindowKey? {
        guard !columns.isEmpty else { return nil }
        let idx = columns.firstIndex { col in
            col.windows.contains(where: { $0.key == current })
        } ?? 0
        let next = (idx + (forward ? 1 : -1) + columns.count) % columns.count
        return columns[next].windows.first?.key
    }

    /// Initial selection for Application Icons mode: the second app's most recent
    /// window, mirroring the grouped/flat rule that the first press moves forward.
    static func initialIconsSelection(columns: [AppColumn]) -> WindowKey? {
        guard !columns.isEmpty else { return nil }
        if columns.count >= 2 {
            return columns[1].windows.first?.key
        }
        if columns[0].windows.count >= 2 {
            return columns[0].windows[1].key
        }
        return columns[0].windows.first?.key
    }

    /// Moves selection vertically:
    /// - In grouped mode: within the current column's window stack.
    /// - In flat mode: between wrapped rows (maintaining column index where possible).
    static func moveVertical(
        current: WindowKey?,
        windows: [WindowItem],
        groupByApp: Bool,
        down: Bool,
        sortOrder: AppSortOrder = .lastUsed,
        flatItemsPerRow: Int = 1
    ) -> WindowKey? {
        guard !windows.isEmpty else { return nil }

        if groupByApp {
            let cols = columns(from: windows, sortOrder: sortOrder)
            guard !cols.isEmpty else { return nil }

            let colIdx = cols.firstIndex { col in
                col.windows.contains(where: { $0.key == current })
            } ?? 0
            let col = cols[colIdx]
            guard !col.windows.isEmpty else { return nil }

            let rowIdx = col.windows.firstIndex(where: { $0.key == current }) ?? 0
            let delta = down ? 1 : -1
            let nextRow = (rowIdx + delta + col.windows.count) % col.windows.count
            return col.windows[nextRow].key
        } else {
            let ordered = WindowSorter.flatWindows(from: windows, sortOrder: sortOrder)
            let rows = SwitcherLayoutGeometry.chunk(ordered, perRow: flatItemsPerRow)
            guard !rows.isEmpty else { return nil }

            let currentIdx = ordered.firstIndex(where: { $0.key == current }) ?? 0
            let perRow = max(1, flatItemsPerRow)
            let currentRow = currentIdx / perRow
            let currentCol = currentIdx % perRow

            let targetRow: Int
            if down {
                targetRow = (currentRow + 1) % rows.count
            } else {
                targetRow = (currentRow - 1 + rows.count) % rows.count
            }
            let targetRowItems = rows[targetRow]
            let clampedCol = min(currentCol, targetRowItems.count - 1)
            return targetRowItems[clampedCol].key
        }
    }
}
