import Combine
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
        view.ticks = model.ticks(onPage: model.page)
        view.zoom = model.zoom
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

    weak var model: LessonPageModel? {
        didSet { pinching = model?.pinch.$isOn.removeDuplicates().sink { [weak self] in self?.isPinched = $0 } }
    }
    var green = LessonGreen() {
        didSet { if green != oldValue { layoutGreen() } }
    }
    var covered: [LessonRect] = [] {
        didSet { if covered != oldValue { layoutCovers() } }
    }
    var ticks = LessonTickSheet() {
        didSet { if ticks != oldValue { layoutTicks() } }
    }
    var overlays: [LessonOverlay] = [] {
        didSet { if overlays != oldValue { paint() } }
    }
    /// How many times the width of the screen the page is laid out at.
    var zoom = 1.0 {
        didSet { if zoom != oldValue { setNeedsLayout() } }
    }

    private var pages: LessonPages?
    private var shown: (number: Int, page: CGPDFPage?)?
    private let paper = LessonPaperView()
    private let tiles = LessonTileView()
    private let greenLayer = CAShapeLayer()
    private let tickLayer = LessonTickLayer()
    private let coverLayer = CAShapeLayer()
    let ink = LessonInkView()
    /// The page and the change of its ink the canvas shows.
    private var inkShown: (page: Int, changedAt: Date?)?
    private lazy var drag = UIPanGestureRecognizer(target: self, action: #selector(dragged))
    private lazy var hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
    private lazy var pinch = LessonPinchRecognizer(target: self, action: #selector(pinched))
    private var isSelecting = false
    private var pinching: AnyCancellable?
    private var isPinched = false {
        didSet { setNeedsLayout() }
    }
    private var watched: (view: UIScrollView, watch: NSKeyValueObservation)?
    private let tick = UISelectionFeedbackGenerator()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = LessonInk.paperColor
        addSubview(paper)
        addSubview(tiles)
        layer.addSublayer(greenLayer)
        layer.addSublayer(tickLayer)
        addSubview(ink)
        layer.addSublayer(coverLayer)
        restyle()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: LessonCanvasView, _) in view.restyle() }
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        for gesture in [tap, drag, hold, pinch] {
            gesture.allowedTouchTypes = Self.fingers
            addGestureRecognizer(gesture)
        }
        drag.maximumNumberOfTouches = 1
        drag.delegate = self
        hold.delegate = self
        pinch.delegate = self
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
        watchScrolling()
    }

    /// The scroll view the page is in.
    private var scroller: UIScrollView? {
        sequence(first: superview, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first
    }

    /// The scroll view moves the page for a finger only, and the ink is told each time the page moves.
    private func watchScrolling() {
        guard let scroller, scroller !== watched?.view else { return }
        scroller.panGestureRecognizer.allowedTouchTypes = Self.fingers
        let watch = scroller.observe(\.contentOffset) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.layoutInk() }
        }
        watched = (scroller, watch)
    }

    /// The ink covers what the screen shows of the page. While he pinches the page, any of it may come on
    /// screen, so it covers all of it, as sharp as the page is unzoomed.
    private func layoutInk() {
        guard !isPinched else { return ink.show(bounds, ofPage: bounds.size, stretchedBy: zoom) }
        let screen = scroller?.bounds.size ?? bounds.size
        let seen = scroller.map { convert($0.bounds, from: $0) } ?? bounds
        ink.show(LessonInkView.window(around: seen, ofPage: bounds.size, screen: screen), ofPage: bounds.size)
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
        paint()
    }

    private var isDark: Bool { traitCollection.userInterfaceStyle == .dark }

    private func restyle() {
        greenLayer.fillColor = LessonInk.playedNote.resolvedColor(with: traitCollection).cgColor
        greenLayer.compositingFilter = isDark ? "multiplyBlendMode" : "screenBlendMode"
        coverLayer.fillColor = LessonInk.cover.resolvedColor(with: traitCollection).cgColor
        layoutTicks()
        paint()
    }

    /// Hands the page to the two views that draw it.
    private func paint() {
        let art = LessonPageArt(page: shown?.page, pages: pages, number: shown?.number ?? 0, overlays: overlays, isDark: isDark)
        paper.art = art
        tiles.art = art
    }

    /// The paper keeps the size the page has unzoomed and is stretched to the page. Zoomed in, the tiles
    /// cover it with the page drawn sharp.
    private func layoutPage() {
        paper.bounds = CGRect(x: 0, y: 0, width: bounds.width / zoom, height: bounds.height / zoom)
        paper.center = CGPoint(x: bounds.midX, y: bounds.midY)
        paper.transform = CGAffineTransform(scaleX: zoom, y: zoom)
        tiles.frame = bounds
        tiles.isHidden = zoom == 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutPage()
        greenLayer.frame = bounds
        tickLayer.frame = bounds
        coverLayer.frame = bounds
        watchScrolling()
        layoutInk()
        layoutGreen()
        layoutTicks()
        layoutCovers()
    }

    private func layoutTicks() {
        tickLayer.show(ticks.ticks, labels: ticks.labels, in: bounds.size, traits: traitCollection)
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

    /// A tap is at an edge of the screen or in its middle, wherever on a zoomed page that is.
    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard let scroller else { return }
        let across = tap.location(in: scroller).x - scroller.bounds.minX
        model?.tapped(atX: across / max(scroller.bounds.width, 1))
    }

    /// Only a sideways drag is ours, so a tall page can still be scrolled up and down, and only a long press on a
    /// bar. A page he has zoomed into is moved by every drag, so none is ours. UIKit asks this of the scroll
    /// view's own drag too, which must always be let through.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        if recognizer === hold {
            let here = fraction(hold.location(in: self))
            return model?.hasBar(atX: here.x, y: here.y) ?? false
        }
        guard recognizer === drag else { return true }
        let velocity = drag.velocity(in: self)
        return zoom == 1 && abs(velocity.x) > abs(velocity.y)
    }

    /// Two fingers that set off the scroll view's drag can still become a pinch, which then takes the page over.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        recognizer === pinch
    }

    /// The page goes where his two fingers go, as it stretches.
    @objc private func pinched(_ pinch: LessonPinchRecognizer) {
        switch pinch.state {
        case .began:
            let here = fraction(pinch.location(in: self))
            model?.pinchBegan(at: CGPoint(x: here.x, y: here.y))
            carry(pinch)
        case .changed:
            carry(pinch)
        case .ended, .cancelled:
            model?.pinchEnded()
        default:
            break
        }
    }

    private func carry(_ pinch: LessonPinchRecognizer) {
        endScrolling()
        model?.pinched(by: pinch.scale, moved: pinch.travel)
    }

    /// The pinch moves the page by itself. A drag of the scroll view that is going on, or that a finger put
    /// back sets off, would move it as well, and only as far as the page went before it was stretched.
    private func endScrolling() {
        guard let drag = scroller?.panGestureRecognizer, drag.state == .began || drag.state == .changed else { return }
        drag.isEnabled = false
        drag.isEnabled = true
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
