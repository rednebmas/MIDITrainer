import UIKit

/// What a page is drawn from: its page of the PDF, the parts of other voicings laid over it, and whether the
/// sheet is inverted for the dark.
nonisolated struct LessonPageArt {
    var page: CGPDFPage?
    var pages: LessonPages?
    var number = 0
    var overlays: [LessonOverlay] = []
    var isDark = false

    /// Draws the part of the page inside `rect`, with the whole page filling `size`: black on white, then
    /// turned inside out for the dark.
    func draw(_ rect: CGRect, in context: CGContext, size: CGSize) {
        guard let page else { return }
        context.setFillColor(UIColor.white.cgColor)
        context.fill(rect)
        LessonPages.draw(page, in: context, size: size)
        pages?.draw(overlays, onPage: number, in: context, size: size)
        guard isDark else { return }
        context.setBlendMode(.difference)
        context.setFillColor(UIColor.white.cgColor)
        context.fill(rect)
    }
}

/// The page at the size it has unzoomed, drawn in one go. Under a page he has zoomed into it is stretched, and
/// so soft, until the tiles over it are drawn.
final class LessonPaperView: UIView {
    var art = LessonPageArt() {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = LessonInk.paperColor
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        art.draw(bounds, in: context, size: bounds.size)
    }
}

/// A page he has zoomed into, drawn sharp from the PDF a tile at a time, so that it costs the memory of the part
/// on screen and not of the whole page at that size. Tiles are drawn off the main thread. They keep one level
/// of detail: with a second, Core Animation drew them at the wrong size under the stretch of a pinch.
final class LessonTileView: UIView {
    private static let tile = CGSize(width: 1024, height: 1024)

    override class var layerClass: AnyClass { CATiledLayer.self }

    var art = LessonPageArt() {
        didSet { keep() }
    }

    private let lock = NSLock()
    private nonisolated(unsafe) var kept = (art: LessonPageArt(), size: CGSize.zero)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        (layer as? CATiledLayer)?.tileSize = Self.tile
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        contentScaleFactor = window?.screen.scale ?? contentScaleFactor
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != kept.size { keep() }
    }

    private func keep() {
        lock.withLock { kept = (art, bounds.size) }
        layer.setNeedsDisplay()
    }

    /// UIKit lets a layer be drawn only for a view that has this.
    override func draw(_ rect: CGRect) {}

    nonisolated override func draw(_ layer: CALayer, in context: CGContext) {
        let (art, size) = lock.withLock { kept }
        UIGraphicsPushContext(context)
        art.draw(context.boundingBoxOfClipPath, in: context, size: size)
        UIGraphicsPopContext()
    }
}
