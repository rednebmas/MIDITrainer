import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A pinch that also says how far its two fingers have gone across the screen since it began. A finger that
/// lifts and comes down again takes hold where it lands, so what the fingers carry never jumps to it.
final class LessonPinchRecognizer: UIPinchGestureRecognizer {
    private(set) var travel = CGSize.zero
    /// Where the two fingers that are down would have been when the pinch began.
    private var grip: CGPoint?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        grip = nil
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard numberOfTouches > 1, state == .began || state == .changed else { return }
        let here = location(in: nil)
        let from = grip ?? CGPoint(x: here.x - travel.width, y: here.y - travel.height)
        grip = from
        travel = CGSize(width: here.x - from.x, height: here.y - from.y)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        grip = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        grip = nil
    }

    override func reset() {
        super.reset()
        grip = nil
        travel = .zero
    }
}
