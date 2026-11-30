import XCTest
@testable import MIDITrainer

final class LessonJudgeTests: XCTestCase {
    private typealias Fixtures = LessonFixtures

    private let notes = [LessonFixtures.note("a", 60, 0, 1), LessonFixtures.note("b", 62, 4, 2, page: 2)]
    private let bars = [
        LessonBar(number: 1, beat: 0, beats: 4, page: 1, rect: LessonRect(x: 0, y: 0, width: 0.5, height: 0.1)),
        LessonBar(number: 2, beat: 4, beats: 4, page: 2, rect: LessonRect(x: 0.5, y: 0, width: 0.5, height: 0.1))
    ]

    /// Tempo 60, so a beat is a second: the first One is at 104 and a pass lasts 8 seconds.
    private func timed(pageLeadBeats: Double = 1) -> TimedJudge {
        let loop = LessonLoop(tempo: 60, beatsPerBar: 4, length: 8, startingAt: 100)
        var take = Fixtures.take(notes, [])
        take.bars = bars
        return TimedJudge(loop: loop, take: take, verifier: WrittenNotesVerifier(), pageLeadBeats: pageLeadBeats)
    }

    private func ordered() -> OrderedJudge {
        var take = Fixtures.take(notes, [], clickOn: false)
        take.bars = bars
        return OrderedJudge(take: take, verifier: WrittenNotesVerifier())
    }

    func testANoteTurnsGreenWhenItLandsInTime() {
        var judge = timed()
        _ = judge.strike(60, at: 104.03)
        XCTAssertEqual(judge.green, ["a"])
        _ = judge.strike(62, at: 108.4)
        XCTAssertEqual(judge.green, ["a"], "late, so left unmarked")
    }

    func testAPassEndsWithTheLoopAndTheNextStartsEmpty() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(62, at: 108)
        XCTAssertEqual(judge.advance(to: 111.9), [])
        XCTAssertEqual(judge.green, ["a", "b"])
        let ended = judge.advance(to: 112.11)
        XCTAssertEqual(ended.map(\.verdict.share), [1])
        XCTAssertEqual(judge.green, [])
        XCTAssertEqual(judge.passNumber(at: 112.11), 2)
    }

    func testATimeThroughWithNothingPlayedIsNotAPass() {
        var judge = timed()
        XCTAssertEqual(judge.advance(to: 113), [])
        _ = judge.strike(60, at: 111.95)
        _ = judge.strike(62, at: 116)
        XCTAssertEqual(judge.advance(to: 113), [], "a key just ahead of the next One belongs to the pass it leads into")
        XCTAssertEqual(judge.advance(to: 120.2).map(\.verdict.share), [1])
    }

    func testAPassHePlayedBadlyIsStillAPass() {
        var judge = timed()
        _ = judge.strike(61, at: 104)
        XCTAssertEqual(judge.advance(to: 112.2).map(\.verdict.share), [0])
    }

    func testStoppingAfterTheLastNoteCountsThePass() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(62, at: 108)
        XCTAssertEqual(judge.finish(at: 108.05), [], "the last note could still be struck")
        XCTAssertEqual(judge.finish(at: 109).map(\.verdict.share), [1])
        XCTAssertEqual(judge.finish(at: 109.5), [], "counted once")
    }

    func testComingInABarLateStartsThePassOnThatBar() {
        var judge = timed()
        XCTAssertEqual(judge.advance(to: 107), [])
        _ = judge.strike(60, at: 108.03)
        XCTAssertEqual(judge.green, ["a"], "his first note is the start, a bar after the count-in ended")
        _ = judge.strike(62, at: 112)
        XCTAssertEqual(judge.green, ["a", "b"])
        XCTAssertEqual(judge.advance(to: 116.2).map(\.verdict.share), [1])
        XCTAssertEqual(judge.passNumber(at: 116.2), 2)
    }

    func testComingInDuringTheFirstBarLeavesTheLoopWhereItIs() {
        var judge = timed()
        _ = judge.strike(61, at: 106)
        _ = judge.strike(62, at: 108)
        XCTAssertEqual(judge.green, ["b"])
    }

    func testThePageWaitsOnTheFirstBarUntilHeComesIn() {
        var judge = timed()
        _ = judge.advance(to: 107.5)
        XCTAssertEqual(judge.page(at: 107.5), 1)
        _ = judge.advance(to: 115.5)
        XCTAssertEqual(judge.page(at: 115.5), 1)
        XCTAssertEqual(judge.passNumber(at: 115.5), 1)
    }

    func testAfterATimeThroughWithNothingPlayedHisNextNotesAreTheStart() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(62, at: 108)
        XCTAssertEqual(judge.advance(to: 112.2).count, 1)
        XCTAssertEqual(judge.advance(to: 120.2), [], "he sat the second time through out")
        _ = judge.advance(to: 123)
        _ = judge.strike(60, at: 124.02)
        XCTAssertEqual(judge.green, ["a"])
        _ = judge.strike(62, at: 128)
        XCTAssertEqual(judge.advance(to: 132.2).map(\.verdict.share), [1])
    }

    func testOnceHeIsInTheLoopNeverWaits() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(62, at: 108)
        XCTAssertEqual(judge.advance(to: 112.2).count, 1)
        _ = judge.advance(to: 115.9)
        _ = judge.strike(62, at: 116)
        XCTAssertEqual(judge.green, ["b"], "he missed the first bar and kept going, so bar 2 is still bar 2")
    }

    func testThePageTurnsABeatBeforeTheMusicReachesIt() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.page(at: 101), 1)
        XCTAssertEqual(judge.page(at: 106.9), 1)
        XCTAssertEqual(judge.page(at: 107.1), 2)
        XCTAssertEqual(judge.page(at: 111.1), 1, "back to the first page for the repeat")
    }

    func testThePageTurnsAsEarlyAsHeHasSetAndTheLineStillLeadsByABeat() {
        var early = timed(pageLeadBeats: 3)
        _ = early.strike(60, at: 104)
        XCTAssertEqual(early.page(at: 104.9), 1)
        XCTAssertEqual(early.page(at: 105.1), 2, "three beats before bar 2")
        XCTAssertEqual(early.bar(at: 105.1)?.number, 1, "the line follows a beat ahead, whatever the page does")
        XCTAssertEqual(early.page(at: 109.1), 1, "and three beats before the repeat")
        var onTime = timed(pageLeadBeats: 0)
        _ = onTime.strike(60, at: 104)
        XCTAssertEqual(onTime.page(at: 107.9), 1)
        XCTAssertEqual(onTime.page(at: 108), 2)
        XCTAssertEqual(timed(pageLeadBeats: 8).page(at: 101), 1, "never before the music starts")
    }

    func testTheMusicIsNowhereUntilHeComesInThenItFollowsTheClick() throws {
        var judge = timed()
        XCTAssertNil(judge.beat(at: 104.5), "the click has started and he has not")
        _ = judge.strike(60, at: 104.03)
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 104.5)), 0.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 111.5)), 7.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 112.25)), 0.25, accuracy: 0.001, "round to the top for the repeat")
    }

    func testAKeyInTheCountInDoesNotStartTheMusicEarly() throws {
        var judge = timed()
        _ = judge.strike(60, at: 102)
        XCTAssertNil(judge.beat(at: 103.9))
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 104.5)), 0.5, accuracy: 0.001)
    }

    func testWithTheClickOffTheMusicIsOnTheNextNoteHeHasToPlay() {
        var judge = ordered()
        XCTAssertNil(judge.beat(at: 0))
        _ = judge.strike(60, at: 0)
        XCTAssertEqual(judge.beat(at: 0), 4)
    }

    func testWithTheClickOffNotesCountInOrderAndThePassEndsOnTheLastNote() {
        var judge = ordered()
        XCTAssertEqual(judge.strike(60, at: 0), [])
        XCTAssertEqual(judge.green, ["a"])
        XCTAssertEqual(judge.page(at: 0), 2, "everything on the first page is played")
        let ended = judge.strike(62, at: 0)
        XCTAssertEqual(ended.map(\.verdict.share), [1])
        XCTAssertEqual(ended.first?.take.clickOn, false)
        XCTAssertEqual(judge.passNumber(at: 0), 2)
        XCTAssertEqual(judge.green, [])
    }

    func testWithTheClickOffStoppingMidwayIsNotAPass() {
        var judge = ordered()
        _ = judge.strike(60, at: 0)
        XCTAssertEqual(judge.finish(at: 0), [])
    }
}
