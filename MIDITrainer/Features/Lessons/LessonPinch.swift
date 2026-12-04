import Combine
import CoreGraphics

/// Two fingers on the page. They stretch the page as it is laid out, about the point between them where they
/// came down, and carry it with them across the screen. Once they lift the page is laid out again at the size
/// and in the place they left it. Stretching and carrying redraw only what watches this, never the whole page.
final class LessonPinch: ObservableObject {
    /// The page is never narrower than the screen, and never more than this many times as wide.
    static let most = 3.0
    /// Let go this close to the width of the screen, the page goes back to it.
    private static let snap = 1.08

    @Published private(set) var stretch = 1.0
    /// How far across the screen the fingers have gone since the pinch began.
    @Published private(set) var travel = CGSize.zero
    @Published private(set) var isOn = false
    /// The point of the page between the fingers, as fractions of the page.
    private(set) var anchor = CGPoint(x: 0.5, y: 0.5)

    func begin(at anchor: CGPoint) {
        self.anchor = anchor
        isOn = true
    }

    /// The fingers are `scale` times as far apart as they came down, on a page laid out at `zoom`, and have
    /// gone `travel` across the screen.
    func stretch(by scale: Double, moved travel: CGSize = .zero, on zoom: Double) {
        stretch = min(max(scale, 1 / zoom), Self.most / zoom)
        self.travel = travel
    }

    /// The fingers lifted. Returns the zoom to lay the page out at.
    func end(on zoom: Double) -> Double {
        let settled = zoom * stretch
        stretch = 1
        travel = .zero
        isOn = false
        return settled < Self.snap ? 1 : settled
    }
}
