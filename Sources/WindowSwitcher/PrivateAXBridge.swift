import ApplicationServices
import CoreGraphics
import Foundation

// MARK: - Private Accessibility API Bridge
//
// All private Accessibility APIs used by WindowSwitcher are isolated in this file.
// See BUILD_NOTES.md for the full inventory and rationale.

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: inout CGWindowID) -> AXError

/// Isolates private Accessibility SPI calls behind a safe Swift interface.
enum PrivateAXBridge {
    /// Resolves the `CGWindowID` backing an `AXUIElement` window, if available.
    static func windowID(for element: AXUIElement) -> CGWindowID? {
        var wid: CGWindowID = 0
        let err = _AXUIElementGetWindow(element, &wid)
        guard err == .success, wid != 0 else {
            return nil
        }
        return wid
    }
}
