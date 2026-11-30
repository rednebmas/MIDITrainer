import XCTest
@testable import MIDITrainer

final class LessonPageDomainTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-11-29")
    private let borrowed = LessonFixtures.bundle("2026-12-07")

    func testABarIsFoundUnderAPointOnItsPage() {
        let comping = lesson.section("score-4")!
        let third = comping.bar(numbered: 3)!
        let found = lesson.bar(atX: third.rect.x + 0.01, y: third.rect.y + 0.01, onPage: 1, preferring: [])
        XCTAssertEqual(found?.section.id, "score-4")
        XCTAssertEqual(found?.bar.number, 3)
        XCTAssertNotEqual(lesson.bar(atX: third.rect.x + 0.01, y: third.rect.y + 0.01, onPage: 2, preferring: [])?.bar.number, 3)
        XCTAssertNil(lesson.bar(atX: 0.5, y: 0.02, onPage: 1, preferring: []))
    }

    func testBarsSharedByTwoSectionsGoToTheOnePreferred() {
        let bar = borrowed.section("score-1")!.bars[0]
        let point = (x: bar.rect.x + 0.01, y: bar.rect.y + 0.005)
        XCTAssertEqual(borrowed.bar(atX: point.x, y: point.y, onPage: 1, preferring: [])?.section.id, "score-1")
        let step = borrowed.section("step-3")!
        XCTAssertEqual(borrowed.bar(atX: point.x, y: point.y, onPage: 1, preferring: [step])?.section.id, "step-3")
    }

    func testADragThatLeavesTheMusicSnapsToTheNearestBar() {
        let comping = lesson.section("score-4")!
        XCTAssertEqual(comping.nearestBar(toX: 0.99, y: 0.99, onPage: 1)?.number, 4)
        XCTAssertEqual(comping.nearestBar(toX: 0.0, y: 0.5, onPage: 1)?.number, 1)
        XCTAssertEqual(comping.nearestBar(toX: 0.99, y: 0.0, onPage: 2)?.number, 8)
        XCTAssertNil(comping.nearestBar(toX: 0.5, y: 0.5, onPage: 3))
    }

    func testAQuestionSaysWhereHeIsAndStartsWithThePianoSkill() {
        let comping = lesson.section("score-4")!
        var context = LessonQuestion.Context(lesson: lesson, page: 2)
        context.bars = (comping, BarSelection(sectionId: comping.id, from: 7, to: 8))
        context.lastPass = (comping, LessonPass(tempo: 62, clickOn: true, share: 0.8, clean: false, offMs: 31, leadMs: 12, missedBars: [8, 12], metronome: nil))
        let question = LessonQuestion("  Why is bar 8 hard?  ", context: context, appInfo: "MIDITrainer 2.1")
        XCTAssertEqual(question?.text, """
        /piano A message from the lesson page in MIDI Trainer.
        Lesson: 2026-11-29 "Slip note on I, IV, V", page 2 of 3
        Highlighted: bars 7 to 8 of "Silent Night, comping" (score-4)
        Last pass: "Silent Night, comping" (score-4) at 62, click on, 80% counted, bars missed: 8, 12

        Why is bar 8 hard?

        MIDITrainer 2.1
        """)
        XCTAssertEqual(question?.from, "Piano lesson")
        XCTAssertEqual(context.suggestions, ["Why didn't bar 8 count?", "Help me with bars 7 to 8", "Write this in another key"])
        XCTAssertNil(LessonQuestion("   ", context: context, appInfo: ""))
    }

    func testAQuestionIsSentAsTextWithNoPictures() throws {
        let question = try XCTUnwrap(LessonQuestion("Hello", context: .init(lesson: lesson, page: 1), appInfo: "app"))
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(question)) as? [String: Any])
        XCTAssertEqual(Set(sent.keys), ["text", "images", "from"])
        XCTAssertEqual((sent["images"] as? [Any])?.count, 0)
    }

    func testControlsOnAdjacentLinesCrowdEachOther() {
        let layout = LessonPageLayout(container: CGSize(width: 1024, height: 1366), aspect: 792.0 / 612)
        let step2 = borrowed.section("step-2")!.anchor
        let score = borrowed.section("score-1")!.anchor
        XCTAssertTrue(layout.isCrowded(step2, among: borrowed.anchors))
        XCTAssertFalse(layout.isCrowded(score, among: borrowed.anchors))
        XCTAssertFalse(layout.isCrowded(borrowed.timers[0].anchor, among: borrowed.anchors), "nothing below the last one")
        XCTAssertFalse(layout.scrolls)
        XCTAssertTrue(LessonPageLayout(container: CGSize(width: 1366, height: 1024), aspect: 792.0 / 612).scrolls)
    }

    func testAStepShowsTheNextPartOfATallPageBeforeTheNextPage() {
        var window = LessonWindow(top: 0, height: 1024, pageHeight: 2400)
        XCTAssertNil(window.step(-1), "nothing above the top")
        XCTAssertEqual(window.step(1), 904, "a little of what was showing stays")
        window.top = 904
        XCTAssertEqual(window.step(1), 1376, "the last step stops at the end of the page")
        XCTAssertEqual(window.step(-1), 0)
        window.top = 1376
        XCTAssertNil(window.step(1), "at the end, so the next page")
        XCTAssertNil(LessonWindow().step(1), "a page that fits has no parts")
    }
}
