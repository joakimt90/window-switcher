import Combine
import CoreGraphics
import Foundation
import AppKit

/// Observable view model driving the SwiftUI switcher panel.
@MainActor
final class SwitcherViewModel: ObservableObject {
    @Published var windows: [WindowItem] = []
    @Published var selectedKey: WindowKey?
    @Published var groupByApp: Bool = true
    @Published var maxStackRows: Int = 6
    @Published var showMinimized: Bool = true
    @Published var sortOrder: AppSortOrder = .lastUsed
    @Published var flatItemsPerRow: Int = 6
    @Published var groupedColumnsPerRow: Int = 4
    @Published var panelSize: SwitcherPanelSize = .medium
    @Published var presentationMode: PresentationMode = .groupedWindows
    @Published var titleDisplay: TitleDisplay = .windowTitle
    @Published var showStateIndicators: Bool = true
    @Published var hoverSelects: Bool = true
    @Published var minimizedPlacement: MinimizedPlacement = .natural
    @Published var searchQuery: String = ""
    @Published var searchEnabled: Bool = true
    /// Transient truthful outcome for failed/unsupported session actions (D06 fix 5).
    @Published var statusMessage: String? = nil
    @Published var thumbnails: [WindowKey: NSImage] = [:]
    @Published var thumbnailStatus: String? = nil

    /// Fuzzy subsequence match over window title and app name (WS-036).
    func matchesSearch(_ item: WindowItem) -> Bool {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return FuzzyMatcher.score(query: query, title: item.title, appName: item.appName) != nil
    }

    /// Windows visible in the session: fuzzy-matched and ranked by score when a
    /// query is set (WS-036), preserving base order when search is empty.
    var searchFilteredWindows: [WindowItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return windows }
        let scored: [(WindowItem, Int)] = windows.compactMap { item in
            guard let score = FuzzyMatcher.score(query: query, title: item.title, appName: item.appName) else {
                return nil
            }
            return (item, score)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0.mruRank < rhs.0.mruRank
            }
            .map(\.0)
    }

    func setSearchQuery(_ query: String) {
        guard searchQuery != query else { return }
        searchQuery = query
        statusMessage = nil
        sanitizeSelection()
    }

    /// Shows a transient outcome message, auto-cleared (D06 fix 5).
    func showStatus(_ message: String, clearAfter seconds: TimeInterval = 1.5) {
        statusMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.statusMessage == message {
                self?.statusMessage = nil
            }
        }
    }

    /// Flat list with suspended windows sunk to the end when configured (C07).
    var placedFlatWindows: [WindowItem] {
        WindowSorter.applyMinimizedPlacement(orderedFlatWindows, placement: minimizedPlacement)
    }

    /// Effective content scale; `.auto` (B05) adapts to the session's window count.
    var effectiveScale: CGFloat {
        panelSize.scale(windowCount: windows.count)
    }

    /// Application Icons mode entries (B02): one per eligible app, most recent window first.
    var iconEntries: [AppColumn] { columns }

    /// Titles mode entries (B03): placed ordered flat window list.
    var titleEntries: [WindowItem] { placedFlatWindows }

    var orderedFlatWindows: [WindowItem] {
        // WS-036: when a search query is active, preserve fuzzy-relevance ranking
        // instead of re-sorting by recency/alphabetical.
        if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
            return searchFilteredWindows
        }
        return WindowSorter.flatWindows(from: searchFilteredWindows, sortOrder: sortOrder)
    }

    var flatRows: [[WindowItem]] {
        SwitcherLayoutGeometry.chunk(placedFlatWindows, perRow: flatItemsPerRow)
    }

    var columns: [AppColumn] {
        SwitcherNavigation.columns(from: searchFilteredWindows, sortOrder: sortOrder)
    }

    var groupedColumnRows: [[AppColumn]] {
        SwitcherLayoutGeometry.chunk(columns, perRow: groupedColumnsPerRow)
    }

    var selectedWindow: WindowItem? {
        if let selectedKey, let match = searchFilteredWindows.first(where: { $0.key == selectedKey }) {
            return match
        }
        // Stale, missing or search-filtered-out key: fall back to the most recent
        // visible window (A10/D06).
        return placedFlatWindows.first
    }

    /// Drops a selection key that no longer resolves in the visible snapshot
    /// (closed window, mid-session refresh or active search filter) (A10/D06).
    func sanitizeSelection() {
        guard let key = selectedKey else { return }
        if !searchFilteredWindows.contains(where: { $0.key == key }) {
            selectedKey = placedFlatWindows.first?.key
        }
    }

    func updateLayoutBounds(maxPanelWidth: CGFloat) {
        let scale = effectiveScale
        let newFlat = SwitcherLayoutGeometry.flatItemsPerRow(
            maxPanelWidth: maxPanelWidth, scale: scale, thumbnails: presentationMode == .thumbnails
        )
        let newGrouped = SwitcherLayoutGeometry.groupedColumnsPerRow(maxPanelWidth: maxPanelWidth, scale: scale)
        if flatItemsPerRow != newFlat { flatItemsPerRow = newFlat }
        if groupedColumnsPerRow != newGrouped { groupedColumnsPerRow = newGrouped }
    }

    func load(windows: [WindowItem], settings: SwitcherSettings, backward: Bool) {
        self.panelSize = settings.panelSize
        self.presentationMode = settings.presentationMode
        self.titleDisplay = settings.titleDisplay
        self.showStateIndicators = settings.showStateIndicators
        self.hoverSelects = settings.hoverSelectionEnabled
        self.minimizedPlacement = settings.minimizedPlacement
        self.searchQuery = "" // each session starts with a clean search state (D06)
        self.statusMessage = nil
        self.thumbnails = [:]
        self.thumbnailStatus = nil
        self.searchEnabled = settings.searchEnabled
        self.windows = windows
        self.groupByApp = settings.presentationMode.usesGroupedColumns
        self.maxStackRows = settings.maxStackRows
        self.showMinimized = settings.showMinimized
        self.sortOrder = settings.sortOrder

        switch settings.presentationMode {
        case .applicationIcons:
            self.selectedKey = SwitcherNavigation.initialIconsSelection(columns: columns)
        case .titles:
            // Single-column list: the "previous" entry is the second list row.
            let ordered = orderedFlatWindows
            self.selectedKey = ordered.count >= 2 ? ordered[1].key : ordered.first?.key
        case .groupedWindows:
            if backward {
                let first = orderedFlatWindows.first?.key
                self.selectedKey = SwitcherNavigation.moveHorizontal(
                    current: first, windows: windows, groupByApp: true,
                    forward: false, sortOrder: settings.sortOrder
                )
            } else {
                self.selectedKey = SwitcherNavigation.initialSelection(
                    windows: windows, groupByApp: true, sortOrder: settings.sortOrder
                )
            }
        case .windowGrid, .thumbnails:
            if backward {
                let first = orderedFlatWindows.first?.key
                self.selectedKey = SwitcherNavigation.moveHorizontal(
                    current: first, windows: windows, groupByApp: false,
                    forward: false, sortOrder: settings.sortOrder
                )
            } else {
                self.selectedKey = SwitcherNavigation.initialSelection(
                    windows: windows, groupByApp: false, sortOrder: settings.sortOrder
                )
            }
        }
    }

    func applySettings(_ settings: SwitcherSettings) {
        self.panelSize = settings.panelSize
        self.presentationMode = settings.presentationMode
        self.titleDisplay = settings.titleDisplay
        self.showStateIndicators = settings.showStateIndicators
        self.hoverSelects = settings.hoverSelectionEnabled
        self.minimizedPlacement = settings.minimizedPlacement
        self.groupByApp = settings.presentationMode.usesGroupedColumns
        self.maxStackRows = settings.maxStackRows
        self.showMinimized = settings.showMinimized
        self.sortOrder = settings.sortOrder
    }

    func navigate(_ direction: HotkeyManager.NavigationDirection) {
        // WS-034: Home / End / 1-9 quick-jump across all presentation modes.
        switch direction {
        case .first:
            if presentationMode == .applicationIcons {
                selectedKey = iconEntries.first?.windows.first?.key
            } else {
                selectedKey = placedFlatWindows.first?.key
            }
            return
        case .last:
            if presentationMode == .applicationIcons {
                selectedKey = iconEntries.last?.windows.first?.key
            } else {
                selectedKey = placedFlatWindows.last?.key
            }
            return
        case .selectIndex(let idx):
            if presentationMode == .applicationIcons {
                if iconEntries.indices.contains(idx) {
                    selectedKey = iconEntries[idx].windows.first?.key
                }
            } else {
                let items = placedFlatWindows
                if items.indices.contains(idx) {
                    selectedKey = items[idx].key
                }
            }
            return
        default:
            break
        }

        switch presentationMode {
        case .applicationIcons:
            switch direction {
            case .tabForward, .right:
                selectedKey = SwitcherNavigation.moveApp(current: selectedKey, columns: columns, forward: true)
            case .tabBackward, .left:
                selectedKey = SwitcherNavigation.moveApp(current: selectedKey, columns: columns, forward: false)
            case .down, .up:
                // Within the selected app's stack: step through its windows.
                let appWindows = columns.first { col in
                    col.windows.contains(where: { $0.key == selectedKey })
                }?.windows ?? []
                guard !appWindows.isEmpty else { return }
                let idx = appWindows.firstIndex(where: { $0.key == selectedKey }) ?? 0
                let delta = direction == .down ? 1 : -1
                selectedKey = appWindows[(idx + delta + appWindows.count) % appWindows.count].key
            case .first, .last, .selectIndex:
                break
            }
        case .titles:
            // Compact single-column list: every axis steps through the list.
            let ordered = orderedFlatWindows
            guard !ordered.isEmpty else { return }
            let idx = ordered.firstIndex(where: { $0.key == selectedKey }) ?? 0
            let delta: Int
            switch direction {
            case .tabBackward, .up, .left: delta = -1
            default: delta = 1
            }
            selectedKey = ordered[(idx + delta + ordered.count) % ordered.count].key
        case .groupedWindows, .windowGrid, .thumbnails:
            // Navigation always walks the visible, search-filtered results (D06 fix 1).
            switch direction {
            case .tabForward, .right:
                selectedKey = SwitcherNavigation.moveHorizontal(
                    current: selectedKey, windows: searchFilteredWindows, groupByApp: groupByApp,
                    forward: true, sortOrder: sortOrder
                )
            case .tabBackward, .left:
                selectedKey = SwitcherNavigation.moveHorizontal(
                    current: selectedKey, windows: searchFilteredWindows, groupByApp: groupByApp,
                    forward: false, sortOrder: sortOrder
                )
            case .down:
                selectedKey = SwitcherNavigation.moveVertical(
                    current: selectedKey, windows: searchFilteredWindows, groupByApp: groupByApp,
                    down: true, sortOrder: sortOrder, flatItemsPerRow: flatItemsPerRow
                )
            case .up:
                selectedKey = SwitcherNavigation.moveVertical(
                    current: selectedKey, windows: searchFilteredWindows, groupByApp: groupByApp,
                    down: false, sortOrder: sortOrder, flatItemsPerRow: flatItemsPerRow
                )
            case .first, .last, .selectIndex:
                break
            }
        }
    }

    func selectByHover(_ key: WindowKey) {
        guard hoverSelects else { return } // C13 optional hover selection
        if selectedKey != key {
            selectedKey = key
        }
    }
}
