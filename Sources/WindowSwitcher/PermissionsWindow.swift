import AppKit
import ApplicationServices
import SwiftUI

enum WindowControlPermission {
    static func settingsPaneName(
        for version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> String {
        if version.majorVersion == 27 && version.minorVersion < 3 {
            return "Device Control and Data Access"
        }
        return "Accessibility"
    }
}

/// Clear onboarding window shown when Accessibility permission is missing.
@MainActor
final class PermissionsWindowController {
    private var window: NSWindow?
    private var pollTimer: Timer?
    var onPermissionGranted: (() -> Void)?

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            startPolling()
            return
        }

        let view = PermissionsOnboardingView(
            onRequestAccess: { [weak self] in
                self?.promptAndOpenSettings()
            },
            onCheckAgain: { [weak self] in
                self?.checkPermission()
            }
        )

        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = "WindowSwitcher Permissions"
        win.styleMask = [.titled, .closable]
        win.isReleasedWhenClosed = false
        win.setContentSize(NSSize(width: 440, height: 240))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.window = win
        startPolling()
    }

    func close() {
        pollTimer?.invalidate()
        pollTimer = nil
        window?.orderOut(nil)
    }

    private func promptAndOpenSettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPermission()
            }
        }
    }

    private func checkPermission() {
        if AXIsProcessTrusted() {
            close()
            onPermissionGranted?()
        }
    }
}

private struct PermissionsOnboardingView: View {
    let onRequestAccess: () -> Void
    let onCheckAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "hand.raised.square.on.square")
                    .font(.system(size: 32))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allow WindowSwitcher to control windows")
                        .font(.headline)
                    Text("WindowSwitcher uses this access to list and focus your windows and listen for its keyboard shortcuts.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            Text("In System Settings → Privacy & Security → \(WindowControlPermission.settingsPaneName()), turn on WindowSwitcher.app.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Text("If WindowSwitcher is missing, add the copy you opened.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Spacer()

            HStack {
                Button("Check Again", action: onCheckAgain)
                Spacer()
                Button("Open System Settings", action: onRequestAccess)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 440, height: 240)
    }
}
