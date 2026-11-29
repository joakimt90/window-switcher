import AppKit
import ApplicationServices
import Foundation

/// Raises and focuses any listed window, un-minimizing it first if needed.
@MainActor
enum Focuser {
    static func focus(_ item: WindowItem) {
        guard let axWin = item.axElement else {
            NSRunningApplication(processIdentifier: item.pid)?.activate()
            return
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
