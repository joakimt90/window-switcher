import CoreGraphics
import GestureSafety
import OSLog

@MainActor
final class TrackpadGestureManager {
    var onSwipe: ((VerticalSwipeDirection) -> Void)?

    var fingerCount = 0 {
        didSet {
            if fingerCount != oldValue {
                recognizers.removeAll()
            }
        }
    }

    private let logger = Logger(subsystem: "com.joakimthomter.windowswitcher", category: "Trackpad")
    private var recognizers: [UInt: GestureTriggerKernel] = [:]
    private var isCapturing = false

    @discardableResult
    func start() -> Bool {
        guard fingerCount > 0 else { return true }
        if isCapturing { return true }

        isCapturing = WSStartTrackpadCapture { [weak self] device, contacts, count in
            self?.handle(device: device, contacts: contacts, count: Int(count))
        }
        logger.notice("Background trackpad capture started: \(self.isCapturing, privacy: .public)")
        return isCapturing
    }

    func stop() {
        guard isCapturing else { return }
        WSStopTrackpadCapture()
        isCapturing = false
        recognizers.removeAll()
    }

    private func handle(device: UInt, contacts: UnsafePointer<WSTrackpadContact>, count: Int) {
        guard count == fingerCount else {
            recognizers.removeValue(forKey: device)
            return
        }
        let points = UnsafeBufferPointer(start: contacts, count: count).map {
            GestureTouchPoint(id: String($0.identifier), position: $0.position)
        }
        if let direction = recognizers[device, default: GestureTriggerKernel()].handle(
            touches: points,
            fingerCount: fingerCount
        ) {
            logger.notice("Recognized a \(self.fingerCount, privacy: .public)-finger vertical swipe")
            onSwipe?(direction)
        }
    }
}
