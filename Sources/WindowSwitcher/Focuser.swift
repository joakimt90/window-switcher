import AppKit
import ApplicationServices
import Foundation

/// Raises and focuses any listed window, unhiding the owning app and un-minimizing
/// the window first when needed. App-only entries activate their application.
@MainActor
enum Focuser {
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
