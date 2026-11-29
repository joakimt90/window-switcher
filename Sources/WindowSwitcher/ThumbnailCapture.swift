import AppKit
import CoreGraphics
import ScreenCaptureKit

/// Keeps every window in the panel, but only requests a small number of previews.
@MainActor
final class ThumbnailCapture {
    nonisolated static let previewLimit = 10
    nonisolated static let initialLimit = 8

    private var task: Task<Void, Never>?
    private var generation = UUID()
    private var pending: [WindowItem] = []
    private var attempted: Set<WindowKey> = []
    private var recentImages: [WindowKey] = []
    private var shareable: [CGWindowID: SCWindow]?
    private var windowsByKey: [WindowKey: WindowItem] = [:]
    private var onImage: ((WindowKey, NSImage?) -> Void)?
    private var onStatus: ((String?) -> Void)?

    static func initialCandidates(
        from windows: [WindowItem], selectedKey: WindowKey?, limit: Int = initialLimit
    ) -> [WindowItem] {
        guard limit > 0 else { return [] }
        let eligible = windows.filter { !$0.isAppOnly && $0.windowID != 0 }
        var candidates: [WindowItem] = []
        if let selected = eligible.first(where: { $0.key == selectedKey }) {
            candidates.append(selected)
        }
        for item in eligible where candidates.count < limit && item.key != selectedKey {
            candidates.append(item)
        }
        return candidates
    }

    func start(
        windows: [WindowItem],
        selectedKey: WindowKey?,
        onImage: @escaping (WindowKey, NSImage?) -> Void,
        onStatus: @escaping (String?) -> Void
    ) {
        stop()
        self.onImage = onImage
        self.onStatus = onStatus
        guard CGPreflightScreenCaptureAccess() else {
            onStatus("Screen Recording access is needed for thumbnails. Grant it in Settings → Switcher.")
            return
        }

        windowsByKey = Dictionary(windows.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        pending = Self.initialCandidates(from: windows, selectedKey: selectedKey)
        pump()
    }

    /// A window beyond the first ten gets a preview when selected. Older images
    /// are evicted so a long session never retains more than ten previews.
    func requestPreview(for key: WindowKey) {
        guard let item = windowsByKey[key], !item.isAppOnly, item.windowID != 0,
              !attempted.contains(key) else { return }
        if let index = pending.firstIndex(where: { $0.key == key }) {
            pending.remove(at: index)
        }
        pending.insert(item, at: 0)
        pump()
    }

    private func pump() {
        guard task == nil, !pending.isEmpty else { return }
        let currentGeneration = generation
        task = Task { [weak self] in
            await self?.capturePending(generation: currentGeneration)
        }
    }

    private func capturePending(generation currentGeneration: UUID) async {
        do {
            if shareable == nil {
                let content = try await SCShareableContent.excludingDesktopWindows(
                    false, onScreenWindowsOnly: false
                )
                guard !Task.isCancelled, generation == currentGeneration else { return }
                shareable = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
            }

            while !pending.isEmpty {
                guard !Task.isCancelled, generation == currentGeneration else { return }
                let item = pending.removeFirst()
                guard attempted.insert(item.key).inserted,
                      let window = shareable?[item.windowID] else { continue }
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
                    guard !Task.isCancelled, generation == currentGeneration else { return }
                    onImage?(item.key, NSImage(cgImage: image, size: size))
                    recentImages.removeAll { $0 == item.key }
                    recentImages.append(item.key)
                    if recentImages.count > Self.previewLimit {
                        let oldest = recentImages.removeFirst()
                        onImage?(oldest, nil)
                    }
                    onStatus?(nil)
                } catch {
                    // Protected or stale windows keep their app-icon fallback.
                }
            }
            if recentImages.isEmpty && !attempted.isEmpty {
                onStatus?("No window previews are available. App icons remain usable.")
            }
        } catch {
            guard !Task.isCancelled, generation == currentGeneration else { return }
            onStatus?("Window previews are unavailable. App icons remain usable.")
        }
        guard generation == currentGeneration else { return }
        task = nil
        if !pending.isEmpty { pump() }
    }

    func stop() {
        task?.cancel()
        task = nil
        generation = UUID()
        pending = []
        attempted = []
        recentImages = []
        shareable = nil
        windowsByKey = [:]
        onImage = nil
        onStatus = nil
    }
}
