import SwiftUI
import UIKit

/// One page of the lesson, drawn from the PDF as vector at the screen's own resolution, each section in the voicing
/// he picked drawn from that voicing's PDF over its part of the page, with the notes he has played painted green, their accidentals and stems with them, and a card over each beat he has
/// to have read already. In the dark the sheet is inverted, white on black, and the green stays green. Taps
/// and drags are reported as fractions of the page. What he wrote with the Pencil lies over the page, under the cards.
struct LessonCanvas: UIViewRepresentable {
    @ObservedObject var model: LessonPageModel
    @ObservedObject private var pencil: LessonPencil

    init(model: LessonPageModel) {
        self.model = model
        pencil = model.pencil
    }

    func makeUIView(context: Context) -> LessonCanvasView {
        let view = LessonCanvasView()
        view.model = model
        return view
    }

    func updateUIView(_ view: LessonCanvasView, context: Context) {
        view.show(page: model.page, of: model.pages)
        view.overlays = model.lesson.overlays(onPage: model.page)
        view.green = model.lesson.green(of: model.player.green, onPage: model.page)
        view.covered = LessonRect.runs(of: model.player.covered.filter { $0.page == model.page }.map(\.rect))
        view.showInk(pencil.drawing(onPage: model.page), onPage: model.page)
        view.ink.isHidden = pencil.isHidden
        view.ink.use(pencil.ink, erasing: pencil.isErasing)
    }
}

final class LessonCanvasView: UIView, UIGestureRecognizerDelegate, UIPencilInteractionDelegate {
    /// A note head's box is grown a little so the whole head changes color.
    private static let notePadding = 0.15
    /// An accidental's or a stem's box is grown by this much, on a page 1024 points wide, to take in its soft
    /// edge and the round ends of its lines.
    private static let markPadding = 0.6

    weak var model: LessonPageModel?
    var green = LessonGreen() {
        didSet { if green != oldValue { layoutGreen() } }
    }
    var covered: [LessonRect] = [] {
        didSet { if covered != oldValue { layoutCovers() } }
    }
    var overlays: [LessonOverlay] = [] {
        didSet { if overlays != oldValue { setNeedsDisplay() } }
    }

    private var pages: LessonPages?
    private var shown: (number: Int, page: CGPDFPage?)?
    private let greenLayer = CAShapeLayer()
    private let coverLayer = CAShapeLayer()
    let ink = LessonInkView()
    /// The page and the change of its ink the canvas shows.
    private var inkShown: (page: Int, changedAt: Date?)?
    private lazy var drag = UIPanGestureRecognizer(target: self, action: #selector(dragged))
    private lazy var hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
    private var isSelecting = false
    private let tick = UISelectionFeedbackGenerator()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = LessonInk.paperColor
        contentMode = .redraw
        layer.addSublayer(greenLayer)
        addSubview(ink)
        layer.addSublayer(coverLayer)
        restyle()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: LessonCanvasView, _) in view.restyle() }
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        for gesture in [tap, drag, hold] {
            gesture.allowedTouchTypes = Self.fingers
            addGestureRecognizer(gesture)
        }
        drag.delegate = self
        hold.delegate = self
        listenToPencil()
    }

    /// The Pencil writes, so the page's taps, drags and scrolling are a finger's.
    private static let fingers = [NSNumber(value: UITouch.TouchType.direct.rawValue)]

    private func listenToPencil() {
        ink.changed = { [weak self] drawing in self?.keepInk(drawing) }
        ink.lifted = { [weak self] in self?.model?.pencil.lifted() }
        addInteraction(UIPencilInteraction(delegate: self))
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        let scroller = sequence(first: superview, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first
        scroller?.panGestureRecognizer.allowedTouchTypes = Self.fingers
    }

    func showInk(_ drawing: LessonInkPage?, onPage page: Int) {
        guard inkShown?.page != page || inkShown?.changedAt != drawing?.changedAt else { return }
        inkShown = (page, drawing?.changedAt)
        ink.show(drawing?.drawing)
    }

    private func keepInk(_ drawing: Data) {
        guard let pencil = model?.pencil, let page = shown?.number else { return }
        pencil.keep(drawing, onPage: page)
        inkShown = (page, pencil.drawing(onPage: page)?.changedAt)
    }

    /// A double tap on the Pencil picks up the eraser and puts it down, unless he has told iPadOS to ignore it.
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        guard UIPencilInteraction.preferredTapAction != .ignore else { return }
        model?.pencil.toggleEraser()
    }

    required init?(coder: NSCoder) { nil }

    func show(page number: Int, of pages: LessonPages) {
        guard shown?.number != number || self.pages !== pages else { return }
        self.pages = pages
        shown = (number, pages.page(number))
        setNeedsDisplay()
    }

    private var isDark: Bool { traitCollection.userInterfaceStyle == .dark }

    private func restyle() {
        greenLayer.fillColor = LessonInk.playedNote.resolvedColor(with: traitCollection).cgColor
        greenLayer.compositingFilter = isDark ? "multiplyBlendMode" : "screenBlendMode"
        coverLayer.fillColor = LessonInk.cover.resolvedColor(with: traitCollection).cgColor
        setNeedsDisplay()
    }

    /// The page is drawn black on white, then turned inside out for the dark.
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let page = shown?.page else { return }
        UIColor.white.setFill()
        context.fill(bounds)
        LessonPages.draw(page, in: context, size: bounds.size)
        pages?.draw(overlays, onPage: shown?.number ?? 0, in: context, size: bounds.size)
        guard isDark else { return }
        context.setBlendMode(.difference)
        context.fill(bounds)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        greenLayer.frame = bounds
        coverLayer.frame = bounds
        ink.frame = bounds
        ink.fit(width: bounds.width)
        layoutGreen()
        layoutCovers()
    }

    private func layoutGreen() {
        let path = CGMutablePath()
        for head in green.heads {
            let box = head.cgRect(in: bounds.size)
            path.addRect(box.insetBy(dx: -box.width * Self.notePadding, dy: -box.height * Self.notePadding))
        }
        let grown = -Self.markPadding * bounds.width / LessonPageLayout.designWidth
        for mark in green.marks {
            path.addRect(mark.cgRect(in: bounds.size).insetBy(dx: grown, dy: grown))
        }
        greenLayer.show(path.isEmpty ? path : path.subtracting(unturned))
    }

    /// A stem keeps its own color beside a green head until every note on it is green.
    private var unturned: CGPath {
        let path = CGMutablePath()
        path.addRects(green.unturned.map { $0.cgRect(in: bounds.size) })
        return path
    }

    private func layoutCovers() {
        coverLayer.show(LessonCover.path(over: covered, in: bounds.size))
    }

    private func fraction(_ point: CGPoint) -> (x: Double, y: Double) {
        (point.x / max(bounds.width, 1), point.y / max(bounds.height, 1))
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        model?.tapped(atX: fraction(tap.location(in: self)).x)
    }

    /// Only a sideways drag is ours, so a tall page can still be scrolled up and down, and only a long press on a
    /// bar. UIKit asks this of the scroll view's own drag too, which must always be let through.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        if recognizer === hold {
            let here = fraction(hold.location(in: self))
            return model?.hasBar(atX: here.x, y: here.y) ?? false
        }
        guard recognizer === drag else { return true }
        let velocity = drag.velocity(in: self)
        return abs(velocity.x) > abs(velocity.y)
    }

    @objc private func dragged(_ drag: UIPanGestureRecognizer) {
        if [.ended, .cancelled].contains(drag.state), !isSelecting { swiped(drag) }
        select(drag.state, from: drag.location(in: self) - drag.translation(in: self), to: drag.location(in: self))
    }

    @objc private func held(_ hold: UILongPressGestureRecognizer) {
        let here = hold.location(in: self)
        select(hold.state, from: here, to: here)
    }

    private func select(_ state: UIGestureRecognizer.State, from start: CGPoint, to here: CGPoint) {
        switch state {
        case .began:
            let start = fraction(start)
            isSelecting = model?.beginSelection(atX: start.x, y: start.y) ?? false
            if isSelecting {
                tick.selectionChanged()
                extendSelection(to: fraction(here))
            }
        case .changed:
            if isSelecting { extendSelection(to: fraction(here)) }
        case .ended, .cancelled:
            if isSelecting { model?.endSelection() }
            isSelecting = false
        default:
            break
        }
    }

    /// A tick under his finger each time a bar joins or leaves the bars on repeat.
    private func extendSelection(to point: (x: Double, y: Double)) {
        let before = model?.selection
        model?.extendSelection(toX: point.x, y: point.y)
        if model?.selection != before { tick.selectionChanged() }
    }

    /// A drag that began off the music steps on or back, like a swipe.
    private func swiped(_ drag: UIPanGestureRecognizer) {
        let travel = drag.translation(in: self).x
        if abs(travel) > 60 { model?.step(travel < 0 ? 1 : -1) }
    }
}

private func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
}
