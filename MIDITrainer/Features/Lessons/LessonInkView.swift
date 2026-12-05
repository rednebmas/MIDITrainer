import PencilKit
import UIKit

/// What he has written on the page, laid over it: PencilKit's canvas, zoomed to the page's size from a drawing kept
/// in the page's own coordinates, so the ink stays on its notes at any size. PencilKit draws the whole of a canvas
/// at once, so the canvas is never more of the page than the screen holds, and follows the page as it moves:
/// a canvas as big as a page he had zoomed into could not be drawn at all. While he pinches such a page, any
/// of it may come on screen, so the canvas is stretched over all of it. Only the Pencil writes. A finger goes
/// on to the page beneath, which keeps its taps, drags and scrolling, and on a device with no Pencil the ink is
/// only shown. PencilKit turns the ink light in the dark, as the sheet is.
final class LessonInkView: PKCanvasView {
    private static let penWidth = 2.2
    /// A change in the drawing is his only while the Pencil touches the page, and a moment after, for the
    /// change PencilKit reports once a stroke is done. A drawing shown from the model is not his change.
    private static let settleSeconds = 0.4

    var changed: ((Data) -> Void)?
    var lifted: (() -> Void)?
    private var touches = 0
    private var fitted: CGFloat = 0
    /// PencilKit calls on into its delegate, so a canvas that is its own delegate calls itself without end.
    private lazy var watcher = Watcher(view: self)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        drawingPolicy = .pencilOnly
        isScrollEnabled = false
        bounces = false
        bouncesZoom = false
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        pinchGestureRecognizer?.isEnabled = false
        isUserInteractionEnabled = UIDevice.current.userInterfaceIdiom == .pad
        delegate = watcher
        #if DEBUG
        if ProcessInfo.processInfo.environment["LESSON_INK_ANY_INPUT"] != nil { drawingPolicy = .anyInput }
        #endif
    }

    required init?(coder: NSCoder) { nil }

    /// The part of a page `page` big that the canvas covers: as much as the screen holds, around what is `seen`.
    static func window(around seen: CGRect, ofPage page: CGSize, screen: CGSize) -> CGRect {
        let size = CGSize(width: min(screen.width, page.width), height: min(screen.height, page.height))
        let left = min(max(seen.midX - size.width / 2, 0), page.width - size.width)
        let top = min(max(seen.midY - size.height / 2, 0), page.height - size.height)
        return CGRect(origin: CGPoint(x: left.rounded(), y: top.rounded()), size: size)
    }

    /// Covers the part `window` of a page laid out `page` big, with the page's own coordinates zoomed to that size.
    /// A canvas `stretch` times smaller than the part it covers is stretched over it, and its ink is that much softer.
    func show(_ window: CGRect, ofPage page: CGSize, stretchedBy stretch: CGFloat = 1) {
        let size = CGSize(width: window.width / stretch, height: window.height / stretch)
        if bounds.size != size { bounds.size = size }
        center = CGPoint(x: window.midX, y: window.midY)
        transform = CGAffineTransform(scaleX: stretch, y: stretch)
        zoom(to: page.width / LessonPageLayout.designWidth / stretch)
        contentSize = CGSize(width: page.width / stretch, height: page.height / stretch)
        contentOffset = CGPoint(x: window.minX / stretch, y: window.minY / stretch)
    }

    private func zoom(to scale: CGFloat) {
        guard scale > 0, scale != fitted else { return }
        fitted = scale
        minimumZoomScale = scale
        maximumZoomScale = scale
        zoomScale = scale
    }

    /// PencilKit takes a drawing saved earlier for an older copy of the one it holds and merges the two at the
    /// next stroke, which brought back a stroke he had undone. The same strokes in a new drawing are taken as they are.
    func show(_ data: Data?) {
        drawing = PKDrawing(strokes: data.flatMap { try? PKDrawing(data: $0) }?.strokes ?? [])
    }

    func use(_ ink: LessonPencil.Ink, erasing: Bool) {
        let color = LessonInk.pencil(ink).resolvedColor(with: Self.light)
        tool = erasing ? PKEraserTool(.vector) : PKInkingTool(.pen, color: color, width: Self.penWidth)
    }

    /// PencilKit keeps an ink's light color and works out its dark one itself.
    private static let light = UITraitCollection(userInterfaceStyle: .light)

    private func began() {
        touches += 1
    }

    private func ended() {
        lifted?()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleSeconds) { [weak self] in
            self?.touches -= 1
        }
    }

    private func drawingChanged() {
        guard touches > 0 else { return }
        changed?(drawing.dataRepresentation())
    }

    private final class Watcher: NSObject, PKCanvasViewDelegate {
        weak var view: LessonInkView?

        init(view: LessonInkView) {
            self.view = view
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) { view?.began() }
        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) { view?.ended() }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { view?.drawingChanged() }
    }

    /// PencilKit's own taps and presses inside the canvas answer a finger too: a tap on a page with ink brought up
    /// its Select All and Insert Space menu. Each touch is checked before they can see it, since PencilKit adds them as it goes.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if drawingPolicy == .pencilOnly { subviews.forEach(Self.leaveToPencil) }
        return super.hitTest(point, with: event)
    }

    private static let pencil = NSNumber(value: UITouch.TouchType.pencil.rawValue)

    private static func leaveToPencil(_ view: UIView) {
        view.gestureRecognizers?.forEach { $0.allowedTouchTypes = $0.allowedTouchTypes.filter { $0 == pencil } }
        view.subviews.forEach(leaveToPencil)
    }

    /// UIKit asks the view a touch lands on whether the page's own gestures may begin. They are the page's to answer.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer.view !== self else { return super.gestureRecognizerShouldBegin(recognizer) }
        return superview?.gestureRecognizerShouldBegin(recognizer) ?? true
    }
}
