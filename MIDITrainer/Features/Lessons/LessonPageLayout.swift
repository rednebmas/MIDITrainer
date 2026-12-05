import CoreGraphics

/// Where the page sits on the screen. The mockup was drawn on a page 1024 points wide, so every size on the
/// page is one of its numbers times `scale`.
struct LessonPageLayout: Equatable {
    static let designWidth = 1024.0
    /// The buttons stay big enough to press on a small page.
    private static let smallestControls = 0.62
    /// Below this distance to the next button down, a full stack of button, tempo and dots would run into it.
    private static let stackHeight = 76.0
    /// What a button with one line under it needs. The coach's sheet leaves this under every timer.
    private static let shortStackHeight = 50.0

    let container: CGSize
    let aspect: Double
    /// How many times the width of the screen the page is laid out at: 1 until he pinches it.
    var zoom = 1.0

    var pageSize: CGSize {
        CGSize(width: container.width * zoom, height: container.width * zoom * aspect)
    }

    /// A page taller or wider than the screen scrolls; one that fits is centered.
    var scrolls: Bool { pageSize.height > container.height + 1 || pageSize.width > container.width + 1 }
    var scale: Double { pageSize.width / Self.designWidth }

    /// Where the scroll view's corner goes when this layout takes over from `old`, whose corner was at `corner`,
    /// so that `anchor`, a point of the page as fractions of it, is `travel` from where it was on the screen:
    /// where his fingers carried it, or as near to there as the page's edges allow.
    func corner(keeping anchor: CGPoint, from old: LessonPageLayout, at corner: CGPoint, moved travel: CGSize = .zero) -> CGPoint {
        let was = old.spot(of: anchor, at: corner)
        let x = anchor.x * pageSize.width - was.x - travel.width
        let y = anchor.y * pageSize.height + margin - was.y - travel.height
        return CGPoint(x: min(max(x, 0), pageSize.width - container.width), y: min(max(y, 0), max(pageSize.height - container.height, 0)))
    }

    /// How far the page, laid out as `old` and stretched to this size about `anchor`, is moved to lie where
    /// this layout will put it once his fingers lift.
    func shift(keeping anchor: CGPoint, from old: LessonPageLayout, at corner: CGPoint, moved travel: CGSize) -> CGSize {
        let was = old.spot(of: anchor, at: corner)
        let next = spot(of: anchor, at: self.corner(keeping: anchor, from: old, at: corner, moved: travel))
        return CGSize(width: next.x - was.x, height: next.y - was.y)
    }

    /// Where on the screen `anchor` is with the scroll view's corner at `corner`.
    private func spot(of anchor: CGPoint, at corner: CGPoint) -> CGPoint {
        CGPoint(x: anchor.x * pageSize.width - corner.x, y: anchor.y * pageSize.height + margin - corner.y)
    }

    /// How far down the screen a place on the page is, `y` a share of the page's height, with the page
    /// scrolled `top` of its height down.
    func screenY(of y: Double, scrolledTo top: Double) -> CGFloat {
        (y - top) * pageSize.height + margin
    }

    /// How far down what the scroll view holds the page begins: a page shorter than the screen is centered.
    private var margin: CGFloat { max((container.height - pageSize.height) / 2, 0) }
    var controlScale: Double { max(scale, Self.smallestControls) }

    func point(_ anchor: LessonAnchor) -> CGPoint {
        CGPoint(x: anchor.x * pageSize.width, y: anchor.y * pageSize.height)
    }

    func rect(_ rect: LessonRect) -> CGRect {
        rect.cgRect(in: pageSize)
    }

    /// The buttons sit in the left margin, centered here.
    var marginX: CGFloat { max(30 * scale, 15 * controlScale + 1) }

    /// Whether the control at `anchor` must take the compact, one-line form to stay clear of the one below it.
    func isCrowded(_ anchor: LessonAnchor, among anchors: [LessonAnchor]) -> Bool {
        room(below: anchor, among: anchors).map { $0 < Self.stackHeight * controlScale } ?? false
    }

    /// How much of their size buttons with one line under them keep, so that each of `stacks` stays clear of
    /// the control below it: all of it, unless the page is too small for the room the sheet leaves. They share
    /// one size, the one that fits the tightest of them.
    func fit(_ stacks: [LessonAnchor], among anchors: [LessonAnchor]) -> Double {
        let tightest = stacks.compactMap { room(below: $0, among: anchors) }.min()
        return tightest.map { min($0 / (Self.shortStackHeight * controlScale), 1) } ?? 1
    }

    /// Timers on a page look alike, so the suggested time goes under all of them or none: under all when each
    /// has one, and the room of a full stack for it.
    func showsSuggestedTime(under timers: [LessonTimer], among anchors: [LessonAnchor]) -> Bool {
        timers.allSatisfy { $0.suggestedSeconds != nil && !isCrowded($0.anchor, among: anchors) }
    }

    private func room(below anchor: LessonAnchor, among anchors: [LessonAnchor]) -> Double? {
        let below = anchors.filter { $0.page == anchor.page && $0.y > anchor.y }.map(\.y).min()
        return below.map { ($0 - anchor.y) * pageSize.height }
    }
}
