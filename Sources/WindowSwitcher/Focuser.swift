import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

/// Session window actions (Batch D). Executed with supported AX/AppKit operations;
/// unsupported operations report failure instead of pretending to succeed.
enum WindowAction: String, Codable, CaseIterable, Hashable {
    case close
    case minimizeRestore
    case toggleFullScreen
    case quitApp
    case hideUnhide

    var label: String {
        switch self {
        case .close: return "Close window"
        case .minimizeRestore: return "Minimize / Restore"
        case .toggleFullScreen: return "Enter / Exit Full Screen"
        case .quitApp: return "Quit application"
        case .hideUnhide: return "Hide / Unhide application"
        }
    }

    /// Suggested session-only bindings (programme Batch D).
    static let defaultBindings: [WindowAction: UInt16] = [
        .close: UInt16(kVK_ANSI_W),
        .minimizeRestore: UInt16(kVK_ANSI_M),
        .toggleFullScreen: UInt16(kVK_ANSI_F),
        .quitApp: UInt16(kVK_ANSI_Q),
        .hideUnhide: UInt16(kVK_ANSI_H)
    ]
}

/// Raises and focuses any listed window, unhiding the owning app and un-minimizing
/// the window first when needed. App-only entries activate their application.
@MainActor
enum Focuser {
    enum ActionResult: Equatable {
        case performed
        case unsupported
        case failed
    }

    /// Whether the item's target can actually receive the action: cheap AX
    /// attribute presence checks for window actions, a live process for app
    /// actions (D06 fix 3). Never relies solely on `axElement != nil`.
    static func supports(_ action: WindowAction, on item: WindowItem) -> Bool {
        let app = NSRunningApplication(processIdentifier: item.pid)

        switch action {
        case .quitApp, .hideUnhide:
            return app != nil

        case .close, .minimizeRestore, .toggleFullScreen:
            guard let axWin = item.axElement, !item.isAppOnly else { return false }
            let attribute: String
            switch action {
            case .close: attribute = kAXCloseButtonAttribute as String
            case .minimizeRestore: attribute = kAXMinimizedAttribute as String
            default: attribute = "AXFullScreen"
            }
            var ref: CFTypeRef?
            return AXUIElementCopyAttributeValue(axWin, attribute as CFString, &ref) == .success
                && ref != nil

        }
    }

    /// Performs a window or app-level action on the item's target (Batch D).
    /// Force-quit is never used; application save dialogs are preserved.
    @discardableResult
    static func perform(_ action: WindowAction, on item: WindowItem) -> ActionResult {
        let app = NSRunningApplication(processIdentifier: item.pid)

        switch action {
        case .quitApp:
            guard let app else { return .failed }
            return app.terminate() ? .performed : .failed

        case .hideUnhide:
            guard let app else { return .failed }
            if app.isHidden { app.unhide() } else { app.hide() }
            return .performed

        case .close, .minimizeRestore, .toggleFullScreen:
            guard let axWin = item.axElement, !item.isAppOnly else { return .unsupported }
            switch action {
            case .close:
                var closeRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(axWin, kAXCloseButtonAttribute as CFString, &closeRef) == .success,
                      let closeButton = closeRef else {
                    return .unsupported
                }
                let result = AXUIElementPerformAction(closeButton as! AXUIElement, kAXPressAction as CFString)
                return result == .success ? .performed : .failed

            case .minimizeRestore:
                var minRef: CFTypeRef?
                let currently = AXUIElementCopyAttributeValue(axWin, kAXMinimizedAttribute as CFString, &minRef) == .success
                    && (minRef as? NSNumber)?.boolValue == true
                let result = AXUIElementSetAttributeValue(
                    axWin, kAXMinimizedAttribute as CFString,
                    currently ? kCFBooleanFalse : kCFBooleanTrue
                )
                return result == .success ? .performed : .failed

            case .toggleFullScreen:
                var fsRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(axWin, "AXFullScreen" as CFString, &fsRef) == .success else {
                    return .unsupported // attribute absent: the app does not support AX fullscreen control
                }
                let currently = (fsRef as? NSNumber)?.boolValue ?? false
                let result = AXUIElementSetAttributeValue(
                    axWin, "AXFullScreen" as CFString,
                    currently ? kCFBooleanFalse : kCFBooleanTrue
                )
                return result == .success ? .performed : .failed

            default:
                return .unsupported
            }
        }
    }

    static func focus(_ item: WindowItem) {
        let app = NSRunningApplication(processIdentifier: item.pid)

        guard let axWin = item.axElement, !item.isAppOnly else {
            // App-only entry (A08) or unavailable element: unhide and activate the app itself.
            if let app {
                if app.isHidden { app.unhide() }
                app.activate()
            }
            return
        }

        // Unhide the owning application first so the window can be raised (A04).
        if let app, app.isHidden {
            app.unhide()
        }

        // Un-minimize first if needed
        var minRef: CFTypeRef?
        let isCurrentlyMinimized: Bool
        if AXUIElementCopyAttributeValue(axWin, kAXMinimizedAttribute as CFString, &minRef) == .success,
           let num = minRef as? NSNumber {
            isCurrentlyMinimized = num.boolValue
        } else {
            isCurrentlyMinimized = item.isMinimized
        }

        if isCurrentlyMinimized {
            AXUIElementSetAttributeValue(axWin, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }

        // Raise and mark as main & focused
        AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(axWin, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(axWin, kAXFocusedAttribute as CFString, kCFBooleanTrue)

        let appEl = AXUIElementCreateApplication(item.pid)
        AXUIElementSetAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, axWin)

        // Activate owning application
        if let app = NSRunningApplication(processIdentifier: item.pid) {
            app.activate()
        }
    }
}
