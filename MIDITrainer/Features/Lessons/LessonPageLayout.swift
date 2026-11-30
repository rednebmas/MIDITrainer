import CoreGraphics

/// Where the page sits on the screen. The mockup was drawn on a page 1024 points wide, so every size on the
/// page is one of its numbers times `scale`.
struct LessonPageLayout: Equatable {
    static let designWidth = 1024.0
    /// The buttons stay big enough to press on a small page.
    private static let smallestControls = 0.62
    /// Below this distance to the next button down, a full stack of button, tempo and dots would run into it.
    private static let stackHeight = 76.0

    let container: CGSize
    let aspect: Double

    var pageSize: CGSize {
        CGSize(width: container.width, height: container.width * aspect)
    }

    /// A page taller than the screen scrolls; one that fits is centered.
    var scrolls: Bool { pageSize.height > container.height + 1 }
    var scale: Double { container.width / Self.designWidth }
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
        let below = anchors.filter { $0.page == anchor.page && $0.y > anchor.y }.map(\.y).min()
        guard let below else { return false }
        return (below - anchor.y) * pageSize.height < Self.stackHeight * controlScale
    }
}
