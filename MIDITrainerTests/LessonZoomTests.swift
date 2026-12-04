import XCTest
@testable import MIDITrainer

final class LessonZoomTests: XCTestCase {
    private let portrait = CGSize(width: 1024, height: 1366)
    private let landscape = CGSize(width: 1366, height: 1024)
    private let aspect = 792.0 / 612

    private func layout(_ container: CGSize, zoom: Double = 1) -> LessonPageLayout {
        LessonPageLayout(container: container, aspect: aspect, zoom: zoom)
    }

    func testAPageHeZoomedIntoIsLaidOutThatManyTimesAsWideAndScrolls() {
        let fitted = layout(portrait)
        let zoomed = layout(portrait, zoom: 2)
        XCTAssertFalse(fitted.scrolls)
        XCTAssertTrue(zoomed.scrolls)
        XCTAssertEqual(zoomed.pageSize.width, 2048)
        XCTAssertEqual(zoomed.pageSize.height, fitted.pageSize.height * 2, accuracy: 0.001)
        XCTAssertEqual(zoomed.scale, 2, "everything on the page grows with it")
    }

    func testThePointHePinchedAboutStaysWhereItWasOnTheScreen() {
        let fitted = layout(portrait)
        let zoomed = layout(portrait, zoom: 2)
        let centered = (portrait.height - fitted.pageSize.height) / 2
        let anchor = CGPoint(x: 0.5, y: 0.5)
        let corner = zoomed.corner(keeping: anchor, from: fitted, at: .zero)
        XCTAssertEqual(anchor.x * zoomed.pageSize.width - corner.x, anchor.x * fitted.pageSize.width, accuracy: 0.001)
        XCTAssertEqual(anchor.y * zoomed.pageSize.height - corner.y, anchor.y * fitted.pageSize.height + centered, accuracy: 0.001)

        let back = fitted.corner(keeping: anchor, from: zoomed, at: corner)
        XCTAssertEqual(back.x, 0, accuracy: 0.001)
        XCTAssertEqual(back.y, 0, accuracy: 0.001)
    }

    func testAPointOnATallPageStaysWhereItWasFromWhereverThePageWasScrolledTo() {
        let fitted = layout(landscape)
        let zoomed = layout(landscape, zoom: 3)
        let anchor = CGPoint(x: 0.25, y: 0.6)
        let scrolled = CGPoint(x: 0, y: 500)
        let corner = zoomed.corner(keeping: anchor, from: fitted, at: scrolled)
        XCTAssertEqual(anchor.x * zoomed.pageSize.width - corner.x, anchor.x * fitted.pageSize.width - scrolled.x, accuracy: 0.001)
        XCTAssertEqual(anchor.y * zoomed.pageSize.height - corner.y, anchor.y * fitted.pageSize.height - scrolled.y, accuracy: 0.001)
    }

    func testAPagePinchedSmallNeverLeavesAGapAtItsEdges() {
        let zoomed = layout(landscape, zoom: 2)
        let less = layout(landscape, zoom: 1.5)
        let farCorner = CGPoint(x: zoomed.pageSize.width - landscape.width, y: zoomed.pageSize.height - landscape.height)
        let corner = less.corner(keeping: .zero, from: zoomed, at: farCorner)
        XCTAssertEqual(corner.x, less.pageSize.width - landscape.width, accuracy: 0.001)
        XCTAssertEqual(corner.y, less.pageSize.height - landscape.height, accuracy: 0.001)
        XCTAssertEqual(layout(portrait).corner(keeping: CGPoint(x: 1, y: 1), from: layout(portrait, zoom: 2), at: .zero), .zero)
    }

    func testThePointBetweenHisFingersGoesWhereTheyCarryIt() {
        let fitted = layout(landscape)
        let zoomed = layout(landscape, zoom: 3)
        let anchor = CGPoint(x: 0.5, y: 0.4)
        let scrolled = CGPoint(x: 0, y: 300)
        let travel = CGSize(width: -400, height: 150)
        let corner = zoomed.corner(keeping: anchor, from: fitted, at: scrolled, moved: travel)
        XCTAssertEqual(anchor.x * zoomed.pageSize.width - corner.x, anchor.x * fitted.pageSize.width - scrolled.x - 400, accuracy: 0.001)
        XCTAssertEqual(anchor.y * zoomed.pageSize.height - corner.y, anchor.y * fitted.pageSize.height - scrolled.y + 150, accuracy: 0.001)
        let shift = zoomed.shift(keeping: anchor, from: fitted, at: scrolled, moved: travel)
        XCTAssertEqual(shift.width, travel.width, accuracy: 0.001, "the stretched page moves as far as his fingers")
        XCTAssertEqual(shift.height, travel.height, accuracy: 0.001)
    }

    func testFromFullyZoomedOutHisFingersCarryThePageToItsEdgeAndNoFurther() {
        let fitted = layout(landscape)
        let zoomed = layout(landscape, zoom: 3)
        let anchor = CGPoint(x: 0.5, y: 0.2)
        let toTheRight = CGSize(width: 5000, height: 0)
        XCTAssertEqual(zoomed.corner(keeping: anchor, from: fitted, at: .zero, moved: toTheRight).x, 0, "the left edge of the page")
        let toTheLeft = CGSize(width: -5000, height: 0)
        XCTAssertEqual(zoomed.corner(keeping: anchor, from: fitted, at: .zero, moved: toTheLeft).x, zoomed.pageSize.width - landscape.width, "the right edge of the page")

        let stretchedLeftEdge = anchor.x * fitted.pageSize.width * (1 - 3)
        XCTAssertEqual(stretchedLeftEdge + zoomed.shift(keeping: anchor, from: fitted, at: .zero, moved: toTheRight).width, 0, accuracy: 0.001, "the stretched page stops with its edge on the screen's")
        XCTAssertEqual(fitted.shift(keeping: anchor, from: fitted, at: .zero, moved: toTheLeft).width, 0, "a page as wide as the screen has nowhere to go sideways")
    }

    func testWhereTheStretchedPageLiesIsWhereItIsLaidOutWhenHeLifts() {
        let old = layout(portrait, zoom: 2)
        let new = layout(portrait, zoom: 1.2)
        let anchor = CGPoint(x: 0.9, y: 0.1)
        let scrolled = CGPoint(x: 700, y: 40)
        let travel = CGSize(width: 260, height: -900)
        let shift = new.shift(keeping: anchor, from: old, at: scrolled, moved: travel)
        let corner = new.corner(keeping: anchor, from: old, at: scrolled, moved: travel)
        let stretch = new.zoom / old.zoom
        let stretchedLeft = -scrolled.x + anchor.x * old.pageSize.width * (1 - stretch) + shift.width
        let stretchedTop = -scrolled.y + anchor.y * old.pageSize.height * (1 - stretch) + shift.height
        XCTAssertEqual(stretchedLeft, -corner.x, accuracy: 0.001)
        XCTAssertEqual(stretchedTop, -corner.y, accuracy: 0.001)
    }

    @MainActor
    func testAPinchKeepsHowFarHisFingersHaveCarriedThePageUntilTheyLift() {
        let pinch = LessonPinch()
        pinch.begin(at: CGPoint(x: 0.3, y: 0.2))
        pinch.stretch(by: 2, moved: CGSize(width: -120, height: 40), on: 1)
        XCTAssertEqual(pinch.travel, CGSize(width: -120, height: 40))
        XCTAssertEqual(pinch.end(on: 1), 2)
        XCTAssertEqual(pinch.travel, .zero, "the page is laid out where they left it, so nothing is left to move")
    }

    @MainActor
    func testAPinchStretchesThePageBetweenTheWidthOfTheScreenAndThreeTimesIt() {
        let pinch = LessonPinch()
        pinch.begin(at: CGPoint(x: 0.3, y: 0.2))
        XCTAssertTrue(pinch.isOn)
        pinch.stretch(by: 10, on: 1)
        XCTAssertEqual(pinch.stretch, LessonPinch.most)
        pinch.stretch(by: 0.1, on: 2)
        XCTAssertEqual(pinch.stretch, 0.5, "never narrower than the screen")
        pinch.stretch(by: 1.2, on: 2)
        XCTAssertEqual(pinch.end(on: 2), 2.4, accuracy: 0.001)
        XCTAssertEqual(pinch.stretch, 1, "the page is laid out at its new size, so nothing is left to stretch")
        XCTAssertFalse(pinch.isOn)
        XCTAssertEqual(pinch.anchor, CGPoint(x: 0.3, y: 0.2))
    }

    @MainActor
    func testAPageLetGoNearlyUnzoomedGoesBackToTheWidthOfTheScreen() {
        let pinch = LessonPinch()
        pinch.begin(at: .zero)
        pinch.stretch(by: 0.52, on: 2)
        XCTAssertEqual(pinch.end(on: 2), 1)
        pinch.begin(at: .zero)
        pinch.stretch(by: 0.6, on: 2)
        XCTAssertEqual(pinch.end(on: 2), 1.2, accuracy: 0.001)
    }

    @MainActor
    func testTheInkCanvasCoversOnlyWhatTheScreenHoldsOfAZoomedPage() {
        let page = layout(landscape, zoom: 3).pageSize
        let seen = CGRect(x: 1200, y: 900, width: landscape.width, height: landscape.height)
        XCTAssertEqual(LessonInkView.window(around: seen, ofPage: page, screen: landscape), seen)

        let pastTheEnd = seen.offsetBy(dx: 5000, dy: 9000)
        let atTheEnd = LessonInkView.window(around: pastTheEnd, ofPage: page, screen: landscape)
        XCTAssertEqual(atTheEnd.maxX, page.width, accuracy: 0.5)
        XCTAssertEqual(atTheEnd.maxY, page.height, accuracy: 0.5)
        XCTAssertEqual(atTheEnd.size, landscape)

        let fitted = layout(portrait).pageSize
        let whole = LessonInkView.window(around: CGRect(x: 0, y: -20, width: 1024, height: 1366), ofPage: fitted, screen: portrait)
        XCTAssertEqual(whole, CGRect(origin: .zero, size: fitted), "a page that fits is covered whole")
    }
}
