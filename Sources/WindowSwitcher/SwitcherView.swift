import AppKit
import SwiftUI

struct SwitcherView: View {
    @ObservedObject var viewModel: SwitcherViewModel
    let maxPanelWidth: CGFloat
    let maxPanelHeight: CGFloat
    let panelBackground: PanelBackground
    let onCommitWindow: (WindowItem) -> Void
    var onWindowAction: ((WindowAction, WindowItem) -> Void)? = nil

    private var scale: CGFloat { viewModel.effectiveScale }
    private var flatTileWidth: CGFloat {
        (viewModel.presentationMode == .thumbnails
            ? SwitcherLayoutGeometry.thumbnailTileWidth
            : SwitcherLayoutGeometry.flatTileWidth) * scale
    }
    private var flatTileHeight: CGFloat { (viewModel.presentationMode == .thumbnails ? 224 : 106) * scale }
    private var flatSpacing: CGFloat { SwitcherLayoutGeometry.flatSpacing * scale }
    private var columnWidth: CGFloat { SwitcherLayoutGeometry.groupedColumnWidth * scale }
    private var groupedSpacing: CGFloat { SwitcherLayoutGeometry.groupedSpacing * scale }
    private var rowHeight: CGFloat { 34 * scale }
    private var appHeaderHeight: CGFloat { 36 * scale }
    private var appHeaderSideWidth: CGFloat { 32 * scale }
    private var panelPadding: CGFloat { SwitcherLayoutGeometry.panelPadding * scale }
    private var panelBackgroundStyle: AnyShapeStyle {
        switch panelBackground {
        case .frosted: return AnyShapeStyle(.ultraThinMaterial)
        case .semiTransparent: return AnyShapeStyle(Color(nsColor: .windowBackgroundColor).opacity(0.62))
        case .transparent: return AnyShapeStyle(Color.clear)
        }
    }
    private func tileFill(selected: Bool, normalOpacity: Double, selectedOpacity: Double) -> Color {
        if panelBackground == .transparent {
            return Color(nsColor: .windowBackgroundColor).opacity(selected ? 0.86 : 0.68)
        }
        return selected ? Color.accentColor.opacity(selectedOpacity) : Color.primary.opacity(normalOpacity)
    }

    var body: some View {
        Group {
            if viewModel.windows.isEmpty {
                emptyState
            } else {
                VStack(spacing: 6) {
                    if viewModel.searchEnabled {
                        searchBar
                    }
                    if viewModel.presentationMode == .thumbnails,
                       let notice = viewModel.thumbnailStatus {
                        Text(notice)
                            .font(.system(size: 11 * scale))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel(notice)
                    }
                    switch viewModel.presentationMode {
                    case .groupedWindows: groupedLayout
                    case .windowGrid, .thumbnails: flatLayout
                    case .applicationIcons: iconsLayout
                    case .titles: titlesLayout
                    }
                }
            }
        }
        .padding(panelPadding)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(panelBackgroundStyle)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                )
        )
        .frame(maxWidth: maxPanelWidth, maxHeight: maxPanelHeight)
    }

    /// Search state row (D06). Typing is captured by the event tap, so the field
    /// is a read-only display of the live query.
    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: viewModel.statusMessage != nil ? "exclamationmark.triangle" : "magnifyingglass")
                .font(.system(size: 11 * scale))
                .foregroundStyle(viewModel.statusMessage != nil ? .yellow : .secondary)
            if let message = viewModel.statusMessage {
                Text(message)
                    .font(.system(size: 12 * scale, weight: .medium))
                    .foregroundStyle(.primary)
            } else if viewModel.searchQuery.isEmpty {
                Text("Type to search")
                    .font(.system(size: 12 * scale))
                    .foregroundStyle(.secondary)
            } else {
                Text(viewModel.searchQuery)
                    .font(.system(size: 12 * scale, weight: .medium))
                    .foregroundStyle(.primary)
                Text("Esc to clear")
                    .font(.system(size: 10 * scale))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(panelBackground == .transparent
                    ? Color(nsColor: .windowBackgroundColor).opacity(0.86)
                    : Color.primary.opacity(0.05))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(viewModel.searchQuery.isEmpty ? "Search ready" : "Search: \(viewModel.searchQuery)")
    }

    /// Session window actions (Batch D) as menu buttons placed directly in the
    /// row's context menu (D06 fix 3 — previously nested one menu inside another).
    /// App-only entries support app-level actions only; each item is disabled
    /// unless the target actually supports it (AX attribute presence), not merely
    /// when an element exists.
    @ViewBuilder
    private func actionMenuItems(for item: WindowItem) -> some View {
        Button(WindowAction.minimizeRestore.label) {
            onWindowAction?(.minimizeRestore, item)
        }
        .disabled(!Focuser.supports(.minimizeRestore, on: item))

        Button(WindowAction.toggleFullScreen.label) {
            onWindowAction?(.toggleFullScreen, item)
        }
        .disabled(!Focuser.supports(.toggleFullScreen, on: item))

        Divider()

        Button(WindowAction.hideUnhide.label) {
            onWindowAction?(.hideUnhide, item)
        }
        .disabled(!Focuser.supports(.hideUnhide, on: item))
        Button(WindowAction.quitApp.label) {
            onWindowAction?(.quitApp, item)
        }
        .disabled(!Focuser.supports(.quitApp, on: item))

        Divider()

        Button(WindowAction.close.label, role: .destructive) {
            onWindowAction?(.close, item)
        }
        .disabled(!Focuser.supports(.close, on: item))
    }

    /// Text shown for a window per the title display choice (B08), with fuzzy
    /// match character highlighting when a search query is active (WS-036).
    private func displayText(_ item: WindowItem) -> String {
        switch viewModel.titleDisplay {
        case .windowTitle: return item.title
        case .appName: return item.appName
        case .both: return item.title == item.appName ? item.title : "\(item.title) — \(item.appName)"
        }
    }

    private func highlightedText(_ raw: String) -> AttributedString {
        var attributed = AttributedString(raw)
        let query = viewModel.searchQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, let match = FuzzyMatcher.match(query: query, in: raw) else {
            return attributed
        }
        let chars = Array(raw)
        for idx in match.matchedIndices where idx < chars.count {
            let start = raw.index(raw.startIndex, offsetBy: idx)
            let end = raw.index(after: start)
            if let attrStart = AttributedString.Index(start, within: attributed),
               let attrEnd = AttributedString.Index(end, within: attributed) {
                attributed[attrStart..<attrEnd].foregroundColor = .accentColor
                attributed[attrStart..<attrEnd].underlineStyle = .single
            }
        }
        return attributed
    }

    /// Compact inline quick-action buttons shown on the selected/hovered tile
    /// so users can minimize, close a window, or quit an app directly from the
    /// grid without reaching for a shortcut or context menu.
    @ViewBuilder
    private func inlineQuickActions(for item: WindowItem, compact: Bool = false) -> some View {
        let canMinimize = Focuser.supports(.minimizeRestore, on: item)
        let canClose = Focuser.supports(.close, on: item)
        let canQuit = Focuser.supports(.quitApp, on: item)
        if onWindowAction != nil, canMinimize || canClose || canQuit {
            HStack(spacing: compact ? 3 : 4) {
                if canMinimize {
                    quickActionButton(
                        systemImage: "minus",
                        tint: .orange,
                        help: WindowAction.minimizeRestore.label,
                        compact: compact
                    ) {
                        onWindowAction?(.minimizeRestore, item)
                    }
                }
                if canClose {
                    quickActionButton(
                        systemImage: "xmark",
                        tint: .red,
                        help: WindowAction.close.label,
                        compact: compact
                    ) {
                        onWindowAction?(.close, item)
                    }
                }
                if canQuit {
                    quickActionButton(
                        systemImage: "power",
                        tint: .primary,
                        help: "Quit \(item.appName)",
                        compact: compact
                    ) {
                        onWindowAction?(.quitApp, item)
                    }
                }
            }
            .padding(.horizontal, compact ? 4 : 5)
            .padding(.vertical, compact ? 2 : 3)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75))
            )
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
        }
    }

    private func quickActionButton(
        systemImage: String,
        tint: Color,
        help: String,
        compact: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: (compact ? 9 : 10) * scale, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: (compact ? 16 : 18) * scale, height: (compact ? 16 : 18) * scale)
                .background(Circle().fill(tint.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    /// Truthful compact state indicators (B06). Space numbers are omitted entirely:
    /// macOS exposes no reliable per-window Space via supported APIs (see A05).
    @ViewBuilder
    private func stateIndicators(_ item: WindowItem) -> some View {
        if viewModel.showStateIndicators, item.isMinimized || item.isHidden || item.isFullScreen {
            HStack(spacing: 3) {
                if item.isMinimized {
                    Image(systemName: "minus.circle")
                }
                if item.isHidden {
                    Image(systemName: "eye.slash")
                }
                if item.isFullScreen {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Application Icons Strip (B02)

    private var iconsLayout: some View {
        let entries = viewModel.iconEntries
        let iconSize: CGFloat = 46 * scale
        let spacing: CGFloat = 10 * scale
        let idealWidth = CGFloat(entries.count) * (iconSize + 16) + CGFloat(max(0, entries.count - 1)) * spacing + 4
        let innerWidth = min(idealWidth, maxPanelWidth - panelPadding * 2)
        let needsScroll = idealWidth > innerWidth
        let selectedColumn = entries.first { col in
            col.windows.contains(where: { $0.key == viewModel.selectedKey })
        }

        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: spacing) {
                    ForEach(entries) { col in
                        iconTile(col, iconSize: iconSize)
                            .id(col.pid)
                    }
                }
                .padding(2)
            }
            .frame(width: innerWidth)
            .onChange(of: viewModel.selectedKey) { _, newKey in
                if let newKey,
                   let owner = entries.first(where: { $0.windows.contains(where: { $0.key == newKey }) }) {
                    withAnimation(.easeOut(duration: 0.08)) {
                        proxy.scrollTo(owner.pid, anchor: .center)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let selectedColumn {
                Text(selectedColumn.appName)
                    .font(.system(size: 12 * scale, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(panelBackground == .transparent
                        ? Color(nsColor: .windowBackgroundColor).opacity(0.86)
                        : Color.primary.opacity(0.08)))
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isSelected)
            }
        }
        .padding(.bottom, 22 * scale)
    }

    private func iconTile(_ column: AppColumn, iconSize: CGFloat) -> some View {
        let isSelected = column.windows.contains(where: { $0.key == viewModel.selectedKey })
        return VStack(spacing: 6) {
            appIconView(column.appIcon, size: iconSize)
                .scaleEffect(isSelected ? 1.16 : 1.0)
            if column.windows.count > 1 {
                Text("\(column.windows.count)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .frame(minWidth: iconSize + 16)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(tileFill(selected: isSelected, normalOpacity: 0.04, selectedOpacity: 0.2))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        )
        .opacity(column.windows.first?.isHidden == true ? 0.6 : 1.0)
        .overlay(alignment: .topTrailing) {
            if isSelected, let first = column.windows.first, Focuser.supports(.quitApp, on: first), onWindowAction != nil {
                quickActionButton(
                    systemImage: "power",
                    tint: .red,
                    help: "Quit \(column.appName)",
                    compact: true
                ) {
                    onWindowAction?(.quitApp, first)
                }
                .padding(4)
            }
        }
        .contentShape(Rectangle())
        .accessibilityLabel("\(column.appName), \(column.windows.count) windows")
        .onHover { hovering in
            guard hovering else { return }
            if let first = column.windows.first {
                viewModel.selectByHover(first.key)
            }
        }
        .onTapGesture {
            if let first = column.windows.first {
                onCommitWindow(first)
            }
        }
        .contextMenu {
            if let first = column.windows.first {
                actionMenuItems(for: first)
            }
        }
    }

    // MARK: - Compact Titles List (B03)

    private var titlesLayout: some View {
        let entries = viewModel.titleEntries
        let rowHeight: CGFloat = 30 * scale
        let idealHeight = CGFloat(entries.count) * rowHeight + 8
        let maxInnerHeight = max(rowHeight, maxPanelHeight - panelPadding * 2)
        let needsScroll = idealHeight > maxInnerHeight

        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: needsScroll) {
                VStack(spacing: 2) {
                    ForEach(entries) { item in
                        titleRow(item, rowHeight: rowHeight)
                            .id(item.key)
                    }
                }
                .padding(2)
            }
            .frame(
                width: min(maxPanelWidth - panelPadding * 2, 460 * scale),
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

    private func titleRow(_ item: WindowItem, rowHeight: CGFloat) -> some View {
        let isSelected = viewModel.selectedKey == item.key
        return HStack(spacing: 8) {
            appIconView(item.appIcon, size: 16 * scale)
                .frame(width: 20 * scale, alignment: .leading)
            Text(highlightedText(displayText(item)))
                .font(.system(size: 12 * scale, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
            if isSelected {
                inlineQuickActions(for: item, compact: true)
            } else {
                stateIndicators(item)
            }
        }
        .frame(height: rowHeight)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(panelBackground == .transparent
                    ? tileFill(selected: isSelected, normalOpacity: 0.68, selectedOpacity: 0.28)
                    : (isSelected ? Color.accentColor.opacity(0.28) : Color.clear))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        )
        .opacity(item.isMinimized || item.isHidden ? 0.55 : 1.0)
        .overlay(alignment: .topTrailing) {
            if isSelected {
                inlineQuickActions(for: item)
                    .padding(6)
            }
        }
        .contentShape(Rectangle())
        .accessibilityLabel(displayText(item))
        .help(item.title)
        .onHover { hovering in
            if hovering {
                viewModel.selectByHover(item.key)
            }
        }
        .onTapGesture {
            onCommitWindow(item)
        }
        .contextMenu {
            actionMenuItems(for: item)
        }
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
            if viewModel.presentationMode == .thumbnails {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.black.opacity(0.12))
                    if let thumbnail = viewModel.thumbnails[item.key] {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .scaledToFit()
                    } else {
                        VStack(spacing: 5) {
                            appIconView(item.appIcon, size: 38 * scale)
                            if item.isAppOnly {
                                Text("No open window")
                                    .font(.system(size: 10 * scale))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(width: flatTileWidth - 16 * scale, height: 116 * scale)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    appIconView(item.appIcon, size: 26 * scale)
                        .padding(3)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                        )
                        .padding(5)
                }
            } else {
                appIconView(item.appIcon, size: 40 * scale)
            }
            if viewModel.titleDisplay != .appName {
                Text(highlightedText(displayText(item)))
                    .font(.system(size: 12 * scale, weight: isSelected ? .semibold : .regular))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
            }
            if viewModel.titleDisplay != .windowTitle {
                Text(item.appName)
                    .font(.system(size: 10 * scale))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            stateIndicators(item)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(width: flatTileWidth, height: flatTileHeight)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tileFill(selected: isSelected, normalOpacity: 0.05, selectedOpacity: 0.24))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        )
        .opacity(item.isMinimized || item.isHidden ? 0.55 : 1.0)
        .overlay(alignment: .topTrailing) {
            if isSelected {
                inlineQuickActions(for: item)
                    .padding(6)
            }
        }
        .contentShape(Rectangle())
        .accessibilityLabel(displayText(item))
        .help(item.title)
        .onHover { hovering in
            if hovering {
                viewModel.selectByHover(item.key)
            }
        }
        .onTapGesture {
            onCommitWindow(item)
        }
        .contextMenu {
            actionMenuItems(for: item)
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
                    .fill(tileFill(selected: isColumnActive, normalOpacity: 0.04, selectedOpacity: 0.14))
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
                .fill(panelBackground == .transparent
                    ? Color(nsColor: .windowBackgroundColor).opacity(0.68)
                    : Color.primary.opacity(isColumnActive ? 0.06 : 0.03))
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
            Text(highlightedText(item.title))
                .font(.system(size: 12 * scale, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
            if isSelected {
                inlineQuickActions(for: item, compact: true)
            } else {
                stateIndicators(item)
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
        .opacity(item.isMinimized || item.isHidden ? 0.55 : 1.0)
        .contentShape(Rectangle())
        .help(item.title)
        .onHover { hovering in
            if hovering {
                viewModel.selectByHover(item.key)
            }
        }
        .onTapGesture {
            onCommitWindow(item)
        }
        .contextMenu {
            actionMenuItems(for: item)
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
