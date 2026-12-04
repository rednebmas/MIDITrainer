import Combine
import CoreGraphics

/// Two fingers on the page. They stretch the page as it is laid out, about the point between them where they
/// came down, and once they lift the page is laid out again at the size they left it. Stretching redraws only
/// what watches this, never the whole page.
final class LessonPinch: ObservableObject {
    /// The page is never narrower than the screen, and never more than this many times as wide.
    static let most = 3.0
    /// Let go this close to the width of the screen, the page goes back to it.
    private static let snap = 1.08

    @Published private(set) var stretch = 1.0
    @Published private(set) var isOn = false
    /// The point of the page between the fingers, as fractions of the page.
    private(set) var anchor = CGPoint(x: 0.5, y: 0.5)

    func begin(at anchor: CGPoint) {
        self.anchor = anchor
        isOn = true
    }

    /// The fingers are `scale` times as far apart as they came down, on a page laid out at `zoom`.
    func stretch(by scale: Double, on zoom: Double) {
        stretch = min(max(scale, 1 / zoom), Self.most / zoom)
    }

    /// The fingers lifted. Returns the zoom to lay the page out at.
    func end(on zoom: Double) -> Double {
        let settled = zoom * stretch
        stretch = 1
        isOn = false
        return settled < Self.snap ? 1 : settled
    }
}
