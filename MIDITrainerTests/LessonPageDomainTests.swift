import SwiftUI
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

    func testASectionsButtonStandsBesideTheFirstLineOfItsBarsOnRepeat() throws {
        let comping = lesson.section("score-4")!
        let anchor = { (from: Int, to: Int, page: Int) in
            BarSelection(sectionId: comping.id, from: from, to: to).anchor(of: comping, onPage: page)
        }
        XCTAssertEqual(try XCTUnwrap(anchor(2, 3, 1)).y, comping.anchor.y, accuracy: 1e-9, "bars of its first line leave it where it is")
        let line = try XCTUnwrap(comping.bar(numbered: 9)).rect
        let moved = try XCTUnwrap(anchor(10, 14, 2))
        XCTAssertEqual(moved, LessonAnchor(page: 2, x: comping.anchor.x, y: moved.y))
        XCTAssertEqual((moved.y - line.y) / line.height, try XCTUnwrap(comping.anchorLevel), accuracy: 1e-9, "level with the staves he plays")
        XCTAssertGreaterThan(moved.y, line.y + line.height / 2, "which are under the singer's")
        XCTAssertEqual(try XCTUnwrap(anchor(3, 6, 2)).y, try XCTUnwrap(anchor(5, 5, 2)).y, "bars that came from the page before")
        XCTAssertNil(anchor(10, 14, 1), "none of them on that page")
        XCTAssertNil(BarSelection(sectionId: "score-5", from: 1, to: 2).anchor(of: comping, onPage: 1), "another section's bars")
    }

    func testAButtonAtALineOfTextStaysThereWhileBorrowedBarsRepeat() {
        let step = borrowed.section("step-2")!
        XCTAssertNil(step.anchorLevel)
        XCTAssertNil(BarSelection(sectionId: step.id, from: 5, to: 8).anchor(of: step, onPage: 1), "the score's own button is beside that line")
    }

    func testTimersOnAPageShareTheSizeThatFitsTheTightestOfThem() {
        let layout = LessonPageLayout(container: CGSize(width: 1024, height: 1366), aspect: 792.0 / 612)
        let lines = { (points: Double) in [0.2, 0.2 + points / 792, 0.5].map { LessonAnchor(page: 1, x: 0.07, y: $0) } }
        let spaced = lines(35.2), adjacent = lines(13.8)
        XCTAssertEqual(layout.fit(spaced, among: spaced), 1, "the sheet leaves 35 points under a timed step")
        XCTAssertEqual(layout.fit(adjacent, among: adjacent), 0.462, accuracy: 0.001)
        XCTAssertEqual(layout.fit([adjacent[2]], among: adjacent), 1, "nothing below the last one")
        let phone = LessonPageLayout(container: CGSize(width: 402, height: 874), aspect: 792.0 / 612)
        XCTAssertEqual(phone.fit(spaced, among: spaced), 0.746, accuracy: 0.001)
    }

    func testTheSuggestedTimeGoesUnderAPagesTimersOnlyWhenEachHasOneAndTheRoomForIt() {
        let layout = LessonPageLayout(container: CGSize(width: 1024, height: 1366), aspect: 792.0 / 612)
        let timer = { (id: String, y: Double, suggested: Int?) in
            LessonTimer(id: id, name: id, suggestedSeconds: suggested, anchor: LessonAnchor(page: 3, x: 0.059, y: y))
        }
        let shows = { (timers: [LessonTimer]) in layout.showsSuggestedTime(under: timers, among: timers.map(\.anchor)) }
        let step = timer("step-3", 0.553, 300)
        XCTAssertTrue(shows([step]))
        XCTAssertTrue(shows([step, timer("step-4", 0.617, 600)]), "each has one, and 50 points of the sheet apart is room for it")
        XCTAssertFalse(shows([step, timer("free-play", 0.617, nil)]), "the 11-30 lesson's last page: free play suggests no time, so neither shows one")
        XCTAssertFalse(shows([step, timer("step-4", 0.588, 600)]), "too close for a second line under the first")
        XCTAssertFalse(shows([timer("free-play", 0.617, nil)]))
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

    func testMusicThatFitsOnTheScreenIsHeldStillAndTallerMusicIsFollowed() {
        let lines = (0..<8).map { CGRect(x: 100, y: 400 + CGFloat($0) * 130, width: 1000, height: 46) }
        let twoLines = Array(lines[0...1])
        XCTAssertEqual(LessonWindow.top(showing: lines[0], of: twoLines, height: 1024), 280)
        XCTAssertEqual(LessonWindow.top(showing: lines[1], of: twoLines, height: 1024), 280, "the loop's first line stays put")
        XCTAssertEqual(LessonWindow.top(showing: lines[1], of: lines, height: 1024), 410, "eight lines do not fit, so its line")
        XCTAssertEqual(LessonWindow.top(showing: CGRect(x: 0, y: 40, width: 10, height: 46), of: [], height: 1024), 0)
    }

    func testThePageMovesOnlyForALineThatIsCutOffAndNeverByANudge() {
        let lines = (0..<8).map { CGRect(x: 100, y: 400 + CGFloat($0) * 130, width: 1000, height: 46) }
        let atTheTop = LessonWindow(top: 0, height: 1024, pageHeight: 1700)
        XCTAssertNil(atTheTop.top(following: lines[0], of: lines), "pressing play with the first line showing moves nothing")
        XCTAssertNil(atTheTop.top(following: lines[3], of: lines))
        XCTAssertEqual(atTheTop.top(following: lines[4], of: lines), 676, "no room under it, so a screen on, as far as the page goes")
        XCTAssertEqual(atTheTop.top(following: lines[5], of: lines), 676, "off the screen")
        let atTheEnd = LessonWindow(top: 676, height: 1024, pageHeight: 1700)
        XCTAssertNil(atTheEnd.top(following: lines[7], of: lines))
        XCTAssertEqual(atTheEnd.top(following: lines[0], of: lines), 280, "the loop came round to a line above")
        let lowOnTheScreen = LessonWindow(top: 350, height: 1024, pageHeight: 1700)
        XCTAssertEqual(lowOnTheScreen.top(following: lines[7], of: lines), 676)
        let nearTheEnd = LessonWindow(top: 350, height: 1024, pageHeight: 1450)
        XCTAssertNil(nearTheEnd.top(following: lines[7], of: lines), "its staves show, and 76 points more is a nudge")
        XCTAssertNil(LessonWindow(top: 380, height: 1024, pageHeight: 1700).top(following: lines[0], of: lines), "nor for the chords over it")
        XCTAssertEqual(LessonWindow(top: 420, height: 1024, pageHeight: 1700).top(following: lines[0], of: lines), 280, "its staves are cut off")
    }

    func testAStaffIsMeasuredFromItsNoteHeads() {
        let single = lesson.section("score-1")!
        XCTAssertEqual(single.staffHeight, single.bars[0].rect.height, accuracy: 0.0003)
        let grand = lesson.section("score-5")!
        XCTAssertEqual(grand.staffHeight, single.staffHeight, accuracy: 0.0003)
        XCTAssertGreaterThan(grand.bars[0].rect.height, 2 * grand.staffHeight)
    }

    func testARepeatSignPutsItsDotsOnTheTopAndBottomStaves() {
        let line = CGRect(x: 100, y: 200, width: 300, height: 120)
        let start = RepeatSign(line: line, isStart: true, staffHeight: 40, scale: 1)
        XCTAssertEqual(start.dots.map(\.y), [215, 225, 295, 305])
        XCTAssertTrue(start.dots.allSatisfy { $0.x > line.minX }, "inside the bars it opens")
        let end = RepeatSign(line: line, isStart: false, staffHeight: 40, scale: 1)
        XCTAssertTrue(end.dots.allSatisfy { $0.x < line.maxX }, "inside the bars it closes")
        let oneStaff = RepeatSign(line: CGRect(x: 0, y: 0, width: 300, height: 40), isStart: true, staffHeight: 40, scale: 1)
        XCTAssertEqual(Set(oneStaff.dots.map(\.y)), [15, 25])
    }

    func testASignThatOpensALineStandsBeforeTheStaffClearOfTheClef() {
        let comping = lesson.section("score-4")!
        XCTAssertTrue(comping.opensItsLine(comping.bar(numbered: 1)!))
        XCTAssertFalse(comping.opensItsLine(comping.bar(numbered: 3)!))
        XCTAssertTrue(comping.opensItsLine(comping.bar(numbered: 5)!), "the first bar of the next page")
        let line = CGRect(x: 100, y: 200, width: 300, height: 40)
        let sign = RepeatSign(line: line, isStart: true, opensLine: true, staffHeight: 40, scale: 1)
        XCTAssertTrue(sign.dots.allSatisfy { $0.x < line.minX })
        XCTAssertLessThan(sign.path.boundingRect.maxX, line.minX)
    }
}
