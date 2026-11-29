import Combine
import CoreGraphics
import Foundation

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

    var orderedFlatWindows: [WindowItem] {
        WindowSorter.flatWindows(from: windows, sortOrder: sortOrder)
    }

    var flatRows: [[WindowItem]] {
        SwitcherLayoutGeometry.chunk(orderedFlatWindows, perRow: flatItemsPerRow)
    }

    var columns: [AppColumn] {
        SwitcherNavigation.columns(from: windows, sortOrder: sortOrder)
    }

    var groupedColumnRows: [[AppColumn]] {
        SwitcherLayoutGeometry.chunk(columns, perRow: groupedColumnsPerRow)
    }

    var selectedWindow: WindowItem? {
        if let selectedKey, let match = windows.first(where: { $0.key == selectedKey }) {
            return match
        }
        // Stale or missing key: fall back to the most recent valid window (A10).
        return orderedFlatWindows.first
    }

    /// Drops a stale selection key after the window snapshot changes mid-session,
    /// keeping the selection on a valid entry instead of a dead reference (A10).
    func sanitizeSelection() {
        guard let key = selectedKey else { return }
        if !windows.contains(where: { $0.key == key }) {
            selectedKey = orderedFlatWindows.first?.key
        }
    }

    func updateLayoutBounds(maxPanelWidth: CGFloat) {
        let newFlat = SwitcherLayoutGeometry.flatItemsPerRow(maxPanelWidth: maxPanelWidth, scale: panelSize.scale)
        let newGrouped = SwitcherLayoutGeometry.groupedColumnsPerRow(maxPanelWidth: maxPanelWidth, scale: panelSize.scale)
        if flatItemsPerRow != newFlat { flatItemsPerRow = newFlat }
        if groupedColumnsPerRow != newGrouped { groupedColumnsPerRow = newGrouped }
    }

    func load(windows: [WindowItem], settings: SwitcherSettings, backward: Bool) {
        self.panelSize = settings.panelSize
        self.windows = windows
        self.groupByApp = settings.groupByApp
        self.maxStackRows = settings.maxStackRows
        self.showMinimized = settings.showMinimized
        self.sortOrder = settings.sortOrder

        if backward {
            let first = orderedFlatWindows.first?.key
            self.selectedKey = SwitcherNavigation.moveHorizontal(
                current: first,
                windows: windows,
                groupByApp: settings.groupByApp,
                forward: false,
                sortOrder: settings.sortOrder
            )
        } else {
            self.selectedKey = SwitcherNavigation.initialSelection(
                windows: windows,
                groupByApp: settings.groupByApp,
                sortOrder: settings.sortOrder
            )
        }
    }

    func applySettings(_ settings: SwitcherSettings) {
        self.panelSize = settings.panelSize
        self.groupByApp = settings.groupByApp
        self.maxStackRows = settings.maxStackRows
        self.showMinimized = settings.showMinimized
        self.sortOrder = settings.sortOrder
    }

    func navigate(_ direction: HotkeyManager.NavigationDirection) {
        switch direction {
        case .tabForward, .right:
            selectedKey = SwitcherNavigation.moveHorizontal(
                current: selectedKey,
                windows: windows,
                groupByApp: groupByApp,
                forward: true,
                sortOrder: sortOrder
            )
        case .tabBackward, .left:
            selectedKey = SwitcherNavigation.moveHorizontal(
                current: selectedKey,
                windows: windows,
                groupByApp: groupByApp,
                forward: false,
                sortOrder: sortOrder
            )
        case .down:
            selectedKey = SwitcherNavigation.moveVertical(
                current: selectedKey,
                windows: windows,
                groupByApp: groupByApp,
                down: true,
                sortOrder: sortOrder,
                flatItemsPerRow: flatItemsPerRow
            )
        case .up:
            selectedKey = SwitcherNavigation.moveVertical(
                current: selectedKey,
                windows: windows,
                groupByApp: groupByApp,
                down: false,
                sortOrder: sortOrder,
                flatItemsPerRow: flatItemsPerRow
            )
        }
    }

    func selectByHover(_ key: WindowKey) {
        if selectedKey != key {
            selectedKey = key
        }
    }
}
