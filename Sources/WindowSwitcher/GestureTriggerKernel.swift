import CoreGraphics

enum VerticalSwipeDirection {
    case up
    case down
}

struct GestureTouchPoint {
    let id: String
    let position: CGPoint
}

struct GestureTriggerKernel {
    private var initialPositions: [String: CGPoint] = [:]
    private var hasFinishedCurrentSwipe = false

    mutating func reset() {
        initialPositions.removeAll()
        hasFinishedCurrentSwipe = false
    }

    mutating func handle(
        touches: [GestureTouchPoint],
        fingerCount: Int
    ) -> VerticalSwipeDirection? {
        guard touches.count == fingerCount else {
            reset()
            return nil
        }

        guard Set(touches.map(\.id)).count == fingerCount else {
            reset()
            return nil
        }
        let currentPositions = Dictionary(uniqueKeysWithValues: touches.map { ($0.id, $0.position) })

        if Set(initialPositions.keys) != Set(currentPositions.keys) {
            initialPositions = currentPositions
            hasFinishedCurrentSwipe = false
            return nil
        }

        guard !hasFinishedCurrentSwipe else { return nil }

        let displacement = touches.reduce(CGPoint.zero) { total, touch in
            let start = initialPositions[touch.id] ?? touch.position
            return CGPoint(
                x: total.x + touch.position.x - start.x,
                y: total.y + touch.position.y - start.y
            )
        }
        let horizontalDistance = abs(displacement.x) / CGFloat(fingerCount)
        let verticalDistance = abs(displacement.y) / CGFloat(fingerCount)
        let minimumDistance: CGFloat = 0.08

        guard max(horizontalDistance, verticalDistance) >= minimumDistance else { return nil }
        hasFinishedCurrentSwipe = true
        guard verticalDistance > horizontalDistance * 1.3 else { return nil }
        return displacement.y > 0 ? .up : .down
    }
}
