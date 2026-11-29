import AppKit
import SwiftUI

struct SwitcherView: View {
    @ObservedObject var viewModel: SwitcherViewModel
    let maxPanelWidth: CGFloat
    let maxPanelHeight: CGFloat
    let onCommitWindow: (WindowItem) -> Void

    private var scale: CGFloat { viewModel.panelSize.scale }
    private var flatTileWidth: CGFloat { SwitcherLayoutGeometry.flatTileWidth * scale }
    private var flatTileHeight: CGFloat { 106 * scale }
    private var flatSpacing: CGFloat { SwitcherLayoutGeometry.flatSpacing * scale }
    private var columnWidth: CGFloat { SwitcherLayoutGeometry.groupedColumnWidth * scale }
    private var groupedSpacing: CGFloat { SwitcherLayoutGeometry.groupedSpacing * scale }
    private var rowHeight: CGFloat { 34 * scale }
    private var appHeaderHeight: CGFloat { 36 * scale }
    private var appHeaderSideWidth: CGFloat { 32 * scale }
    private var panelPadding: CGFloat { SwitcherLayoutGeometry.panelPadding * scale }

    var body: some View {
        Group {
            if viewModel.windows.isEmpty {
                emptyState
            } else if viewModel.groupByApp {
                groupedLayout
            } else {
                flatLayout
            }
        }
        .padding(panelPadding)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                )
        )
        .frame(maxWidth: maxPanelWidth, maxHeight: maxPanelHeight)
    }

    private var emptyState: some View {
        Text("No open windows")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
    }

    // MARK: - Flat Wrapped Grid (groupByApp = false)

    private var flatLayout: some View {
        let rows = viewModel.flatRows
        let rowCount = rows.count
        let maxCols = rows.map(\.count).max() ?? 1
        let idealWidth = CGFloat(maxCols) * flatTileWidth + CGFloat(max(0, maxCols - 1)) * flatSpacing + 4
        let idealHeight = CGFloat(rowCount) * flatTileHeight + CGFloat(max(0, rowCount - 1)) * flatSpacing + 4
        let maxInnerHeight = max(flatTileHeight, maxPanelHeight - panelPadding * 2)
        let needsScroll = idealHeight > maxInnerHeight

        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: needsScroll) {
                VStack(alignment: .leading, spacing: flatSpacing) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: flatSpacing) {
                            ForEach(row) { item in
                                flatTile(item)
                                    .id(item.key)
                            }
                        }
                    }
                }
                .padding(2)
            }
            .frame(
                width: min(idealWidth, maxPanelWidth - panelPadding * 2),
                height: min(idealHeight, maxInnerHeight)
            )
            .onChange(of: viewModel.selectedKey) { _, newKey in
                if let newKey {
                    withAnimation(.easeOut(duration: 0.08)) {
                        proxy.scrollTo(newKey, anchor: .center)
                    }
                }
            }
        }
    }

    private func flatTile(_ item: WindowItem) -> some View {
        let isSelected = viewModel.selectedKey == item.key
        return VStack(spacing: 8) {
            appIconView(item.appIcon, size: 40 * scale)
            Text(item.title)
                .font(.system(size: 12 * scale, weight: isSelected ? .semibold : .regular))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)
            Text(item.appName)
                .font(.system(size: 10 * scale))
                .lineLimit(1)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(width: flatTileWidth, height: flatTileHeight)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        )
        .opacity(item.isMinimized ? 0.55 : 1.0)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                viewModel.selectByHover(item.key)
            }
        }
        .onTapGesture {
            onCommitWindow(item)
        }
    }

    // MARK: - Grouped Wrapped Columns (groupByApp = true)

    private var groupedLayout: some View {
        let columnRows = viewModel.groupedColumnRows
        let maxCols = columnRows.map(\.count).max() ?? 1
        let idealWidth = CGFloat(maxCols) * columnWidth + CGFloat(max(0, maxCols - 1)) * groupedSpacing + 4
        let idealHeight = estimatedGroupedHeight(rows: columnRows)
        let maxInnerHeight = max(140, maxPanelHeight - panelPadding * 2)
        let needsScroll = idealHeight > maxInnerHeight

        return ScrollViewReader { outerProxy in
            ScrollView(.vertical, showsIndicators: needsScroll) {
                VStack(alignment: .leading, spacing: groupedSpacing) {
                    ForEach(Array(columnRows.enumerated()), id: \.offset) { _, rowCols in
                        HStack(alignment: .top, spacing: groupedSpacing) {
                            ForEach(rowCols) { col in
                                appColumnView(col)
                                    .id(col.pid)
                            }
                        }
                    }
                }
                .padding(2)
            }
            .frame(
                width: min(idealWidth, maxPanelWidth - panelPadding * 2),
                height: min(idealHeight, maxInnerHeight)
            )
            .onChange(of: viewModel.selectedKey) { _, newKey in
                if let newKey,
                   let ownerCol = viewModel.columns.first(where: { $0.windows.contains(where: { $0.key == newKey }) }) {
                    withAnimation(.easeOut(duration: 0.08)) {
                        outerProxy.scrollTo(ownerCol.pid, anchor: .center)
                    }
                }
            }
        }
    }

    private func estimatedColumnHeight(_ column: AppColumn) -> CGFloat {
        let visibleRows = min(column.windows.count, viewModel.maxStackRows)
        let listHeight = CGFloat(max(1, visibleRows)) * rowHeight + CGFloat(max(0, visibleRows - 1)) * 4
        return appHeaderHeight + 6 + listHeight + 16
    }

    private func estimatedGroupedHeight(rows: [[AppColumn]]) -> CGFloat {
        guard !rows.isEmpty else { return 80 }
        let rowHeights = rows.map { row in
            row.map { estimatedColumnHeight($0) }.max() ?? 100
        }
        let sum = rowHeights.reduce(0, +)
        return sum + CGFloat(max(0, rows.count - 1)) * groupedSpacing + 4
    }

    private func appColumnView(_ column: AppColumn) -> some View {
        let isColumnActive = column.windows.contains(where: { $0.key == viewModel.selectedKey })
        let visibleRows = min(column.windows.count, viewModel.maxStackRows)
        let listHeight = CGFloat(max(1, visibleRows)) * rowHeight + CGFloat(max(0, visibleRows - 1)) * 4

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                appIconView(column.appIcon, size: 30 * scale)
                    .frame(width: appHeaderSideWidth, alignment: .leading)
                    .accessibilityHidden(true)
                Text(column.appName)
                    .textCase(.uppercase)
                    .font(.system(size: 13 * scale, weight: .bold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                Color.clear
                    .frame(width: appHeaderSideWidth)
                    .accessibilityHidden(true)
                    .overlay(alignment: .trailing) {
                        if column.windows.count > 1 {
                            Text("\(column.windows.count)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                                .accessibilityLabel("\(column.windows.count) windows")
                        }
                    }
            }
            .padding(.horizontal, 4)
            .frame(height: appHeaderHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isColumnActive ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04))
            )

            // Vertical Stack of Windows (scrollable beyond maxStackRows)
            ScrollViewReader { rowProxy in
                ScrollView(.vertical, showsIndicators: column.windows.count > viewModel.maxStackRows) {
                    VStack(spacing: 4) {
                        ForEach(column.windows) { item in
                            groupedWindowRow(item)
                                .id(item.key)
                        }
                    }
                }
                .frame(height: listHeight)
                .onChange(of: viewModel.selectedKey) { _, newKey in
                    if let newKey, column.windows.contains(where: { $0.key == newKey }) {
                        withAnimation(.easeOut(duration: 0.08)) {
                            rowProxy.scrollTo(newKey, anchor: .center)
                        }
                    }
                }
            }
        }
        .padding(8)
        .frame(width: columnWidth)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(isColumnActive ? 0.06 : 0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isColumnActive ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
                )
        )
    }

    private func groupedWindowRow(_ item: WindowItem) -> some View {
        let isSelected = viewModel.selectedKey == item.key
        return HStack(spacing: 8) {
            appIconView(item.appIcon, size: 16 * scale)
            Text(item.title)
                .font(.system(size: 12 * scale, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
            if item.isMinimized {
                Image(systemName: "minus.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: rowHeight)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.28) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        )
        .opacity(item.isMinimized ? 0.55 : 1.0)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                viewModel.selectByHover(item.key)
            }
        }
        .onTapGesture {
            onCommitWindow(item)
        }
    }

    @ViewBuilder
    private func appIconView(_ image: NSImage?, size: CGFloat) -> some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            Image(systemName: "app.dashed")
                .resizable()
                .frame(width: size, height: size)
                .foregroundStyle(.secondary)
        }
    }
}
