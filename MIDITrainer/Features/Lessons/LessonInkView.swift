import PencilKit
import UIKit

/// What he has written on the page, laid over it: PencilKit's canvas, zoomed to the page's size from a drawing kept
/// in the page's own coordinates, so the ink stays on its notes at any size. Only the Pencil writes. A finger goes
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

    /// Zooms the page's own coordinates to `width` points.
    func fit(width: CGFloat) {
        let scale = width / LessonPageLayout.designWidth
        guard scale > 0 else { return }
        minimumZoomScale = scale
        maximumZoomScale = scale
        zoomScale = scale
        contentSize = bounds.size
        contentOffset = .zero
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

    /// UIKit asks the view a touch lands on whether the page's own gestures may begin. They are the page's to answer.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer.view !== self else { return super.gestureRecognizerShouldBegin(recognizer) }
        return superview?.gestureRecognizerShouldBegin(recognizer) ?? true
    }
}
