import AppKit
import SwiftUI

/// NSHostingView subclass that accepts the very first mouse click even on a non-activating NSPanel.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

/// Non-activating NSPanel that never steals focus while still accepting immediate mouse clicks.
private final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Non-activating floating NSPanel that hosts the SwiftUI SwitcherView on the active display.
@MainActor
final class SwitcherPanelController {
    private let panel: NonActivatingPanel
    private let viewModel: SwitcherViewModel
    private let onCommit: (WindowItem) -> Void
    private let onWindowAction: (WindowAction, WindowItem) -> Void
    private let onOutsideClick: () -> Void
    private var hostingView: FirstMouseHostingView<SwitcherView>?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?

    var isVisible: Bool {
        panel.isVisible && !NSApp.isHidden
    }

    /// Ensures an already-open panel is unhidden and ordered front on the active Space.
    func ensureOnScreen() {
        if NSApp.isHidden {
            NSApp.unhideWithoutActivation()
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    init(
        viewModel: SwitcherViewModel,
        onCommit: @escaping (WindowItem) -> Void,
        onWindowAction: @escaping (WindowAction, WindowItem) -> Void,
        onOutsideClick: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onCommit = onCommit
        self.onWindowAction = onWindowAction
        self.onOutsideClick = onOutsideClick

        let p = NonActivatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 180),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.level = .popUpMenu
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.worksWhenModal = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.ignoresMouseEvents = false
        p.animationBehavior = .none

        self.panel = p
    }

    func show(on screen: NSScreen?, appearance: SwitcherAppearance, background: PanelBackground) {
        switch appearance {
        case .system: panel.appearance = nil
        case .light: panel.appearance = NSAppearance(named: .aqua)
        case .dark: panel.appearance = NSAppearance(named: .darkAqua)
        }
        let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        let margin = SwitcherLayoutGeometry.screenMargin
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let maxWidth = max(260, visibleFrame.width - margin * 2)
        let maxHeight = max(160, visibleFrame.height - margin * 2)

        viewModel.updateLayoutBounds(maxPanelWidth: maxWidth)

        let rootView = SwitcherView(
            viewModel: viewModel,
            maxPanelWidth: maxWidth,
            maxPanelHeight: maxHeight,
            panelBackground: background,
            onCommitWindow: onCommit,
            onWindowAction: onWindowAction
        )

        if let hosting = hostingView {
            hosting.rootView = rootView
        } else {
            let hosting = FirstMouseHostingView(rootView: rootView)
            hosting.translatesAutoresizingMaskIntoConstraints = false
            panel.contentView = hosting
            self.hostingView = hosting
        }

        resizeAndCenter(on: targetScreen, maxWidth: maxWidth, maxHeight: maxHeight)
        installOutsideClickMonitors()

        if NSApp.isHidden {
            NSApp.unhideWithoutActivation()
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func relayoutIfVisible(on screen: NSScreen?, appearance: SwitcherAppearance, background: PanelBackground) {
        guard panel.isVisible else { return }
        show(on: screen, appearance: appearance, background: background)
    }

    func hide() {
        removeOutsideClickMonitors()
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    private func resizeAndCenter(on screen: NSScreen?, maxWidth: CGFloat, maxHeight: CGFloat) {
        guard let contentView = panel.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        var fitting = contentView.fittingSize
        fitting.width = min(fitting.width, maxWidth)
        fitting.height = min(fitting.height, maxHeight)

        if let screen {
            let vf = screen.visibleFrame
            let originX = vf.midX - fitting.width / 2
            let originY = vf.midY - fitting.height / 2
            panel.setFrame(NSRect(x: originX, y: originY, width: fitting.width, height: fitting.height), display: true)
        } else {
            panel.setContentSize(fitting)
            panel.center()
        }
    }

    private func installOutsideClickMonitors() {
        guard globalClickMonitor == nil else { return }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible else { return }
                let mouse = NSEvent.mouseLocation
                if !self.panel.frame.contains(mouse) {
                    self.onOutsideClick()
                }
            }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            let mouse = NSEvent.mouseLocation
            if !self.panel.frame.contains(mouse) {
                self.onOutsideClick()
            }
            return event
        }
    }

    private func removeOutsideClickMonitors() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localClickMonitor {
            NSEvent.removeMonitor(monitor)
            localClickMonitor = nil
        }
    }
}
