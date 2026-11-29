import AppKit
import CoreGraphics
import ScreenCaptureKit

/// One-shot, session-only window previews. No stream or background refresh runs.
@MainActor
final class ThumbnailCapture {
    private var task: Task<Void, Never>?

    func start(
        windows: [WindowItem],
        onImage: @escaping (WindowKey, NSImage) -> Void,
        onStatus: @escaping (String?) -> Void
    ) {
        stop()
        guard CGPreflightScreenCaptureAccess() else {
            onStatus("Screen Recording access is needed for thumbnails. Grant it in Settings → Switcher.")
            return
        }

        let candidates = windows.filter { !$0.isAppOnly && $0.windowID != 0 }
        task = Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(
                    false, onScreenWindowsOnly: false
                )
                var shareable: [CGWindowID: SCWindow] = [:]
                for window in content.windows {
                    shareable[window.windowID] = window
                }
                var captured = 0

                for item in candidates {
                    guard !Task.isCancelled else { return }
                    guard let window = shareable[item.windowID] else { continue }
                    let size = window.frame.size
                    guard size.width > 0, size.height > 0 else { continue }

                    let configuration = SCStreamConfiguration()
                    let scale = min(320 / size.width, 200 / size.height)
                    configuration.width = max(1, Int(size.width * scale))
                    configuration.height = max(1, Int(size.height * scale))
                    do {
                        let image = try await SCScreenshotManager.captureImage(
                            contentFilter: SCContentFilter(desktopIndependentWindow: window),
                            configuration: configuration
                        )
                        guard !Task.isCancelled else { return }
                        onImage(item.key, NSImage(cgImage: image, size: size))
                        captured += 1
                    } catch {
                        // Keep the app-icon fallback for protected or stale windows.
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }

                if !Task.isCancelled && captured == 0 && !candidates.isEmpty {
                    onStatus("No window previews are available. App icons remain usable.")
                }
            } catch {
                guard !Task.isCancelled else { return }
                onStatus("Window previews are unavailable. App icons remain usable.")
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
