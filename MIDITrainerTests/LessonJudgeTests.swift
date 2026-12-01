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

    /// The same grid over other notes, with a bar of four beats for every bar they are written in.
    private func timed(_ notes: [LessonNote]) -> TimedJudge {
        var take = Fixtures.take(notes, [])
        take.bars = Set(notes.map(\.bar)).sorted().map { Fixtures.bar($0, beat: Double($0 - 1) * 4, beats: 4) }
        let loop = LessonLoop(tempo: 60, beatsPerBar: 4, length: Double(take.bars.count) * 4, startingAt: 100)
        return TimedJudge(loop: loop, take: take, verifier: WrittenNotesVerifier())
    }

    private func threeBars(third: Int) -> [LessonNote] {
        [Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 4, 2), Fixtures.note("c", third, 8, 3)]
    }

    /// Bars 1 and 2 of "My Favorite Things, in time" (the 11-30 lesson): a bass note on 1 and a voicing on 2,
    /// in three, at 60. The first One is at 2.45.
    private func favoriteThings() -> TimedJudge {
        favoriteThings([
            Fixtures.note("e", 40, 0, 1), Fixtures.note("d", 50, 1, 1), Fixtures.note("g", 55, 1, 1), Fixtures.note("b", 59, 1, 1),
            Fixtures.note("fs", 42, 3, 2), Fixtures.note("e3", 52, 4, 2), Fixtures.note("a", 57, 4, 2), Fixtures.note("cs", 61, 4, 2)
        ], startingAt: -0.55)
    }

    /// Bars 9 to 12 of the same lesson. The first One is at 313.981.
    private func favoriteThingsFromBar9() -> TimedJudge {
        favoriteThings([
            Fixtures.note("a2", 45, 24, 9), Fixtures.note("e3", 52, 25, 9), Fixtures.note("g3", 55, 25, 9), Fixtures.note("c4", 60, 25, 9),
            Fixtures.note("d3", 50, 27, 10), Fixtures.note("fs3", 54, 28, 10), Fixtures.note("c4b", 60, 28, 10),
            Fixtures.note("g2", 43, 30, 11), Fixtures.note("fs3b", 54, 31, 11), Fixtures.note("b3", 59, 31, 11), Fixtures.note("d4", 62, 31, 11),
            Fixtures.note("c3", 48, 33, 12), Fixtures.note("e3b", 52, 34, 12), Fixtures.note("g3b", 55, 34, 12), Fixtures.note("a3", 57, 34, 12)
        ], startingAt: 310.981)
    }

    /// The bars `notes` are written in, on repeat in three at 60, with the count-in beginning at `start`.
    private func favoriteThings(_ notes: [LessonNote], startingAt start: TimeInterval) -> TimedJudge {
        var take = Fixtures.take(notes, [])
        take.beatsPerBar = 3
        take.bars = Set(notes.map(\.bar)).sorted().map { Fixtures.bar($0, beat: Double($0 - 1) * 3, beats: 3) }
        let loop = LessonLoop(
            tempo: 60, beatsPerBar: 3, firstBeat: take.bars[0].beat, length: Double(take.bars.count) * 3, startingAt: start
        )
        return TimedJudge(loop: loop, take: take, verifier: WrittenNotesVerifier())
    }

    /// Strikes each key at its time, with the clock ticking between them as it does while a section plays.
    private func play(_ keys: [(time: TimeInterval, midi: Int)], on judge: inout TimedJudge) {
        for key in keys {
            var now = (key.time * 20).rounded(.down) / 20 - 1
            while now < key.time {
                _ = judge.advance(to: now)
                now += 0.05
            }
            _ = judge.strike(key.midi, at: key.time)
        }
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

    func testHisFirstNotesOnAnotherBarAfterAMissStartTheMusicAgainThere() throws {
        var judge = timed()
        _ = judge.strike(61, at: 104)
        _ = judge.strike(60, at: 108.02)
        XCTAssertEqual(judge.green, ["a"], "bar 2 of the loop is his bar 1 now")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 108.5)), 0.5, accuracy: 0.001)
        XCTAssertEqual(judge.page(at: 108.5), 1)
        _ = judge.strike(62, at: 112)
        XCTAssertEqual(judge.green, ["a", "b"])
        XCTAssertEqual(judge.advance(to: 116.2).map(\.verdict.share), [1])
        XCTAssertEqual(judge.passNumber(at: 116.2), 2)
    }

    func testAFirstNoteStruckJustAheadOfTheBarStartsTheMusicAgainToo() {
        var judge = timed()
        _ = judge.strike(61, at: 104)
        _ = judge.strike(60, at: 107.95)
        _ = judge.advance(to: 108.05)
        XCTAssertEqual(judge.green, ["a"])
    }

    func testAWrongNoteAfterABarHePlayedRightNeverStartsTheMusicAgain() throws {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(60, at: 108)
        XCTAssertEqual(judge.green, ["a"], "the first note again, where bar 2 is written: a wrong note and no more")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 108.5)), 4.5, accuracy: 0.001)
    }

    func testHisFirstNotesWhereTheyAreWrittenAgainKeepGoing() throws {
        var judge = timed(threeBars(third: 60))
        _ = judge.strike(60, at: 104)
        _ = judge.strike(60, at: 112)
        XCTAssertEqual(judge.green, ["a", "c"], "he sat bar 2 out and came back in on bar 3, which opens as bar 1 does")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 112.5)), 8.5, accuracy: 0.001)
    }

    func testOnlyTheFirstNotesStartTheMusicAgain() throws {
        var judge = timed([Fixtures.note("a", 60, 0, 1), Fixtures.note("a2", 64, 1, 1), Fixtures.note("b", 62, 4, 2)])
        _ = judge.strike(61, at: 104)
        _ = judge.strike(64, at: 109)
        XCTAssertEqual(judge.green, [])
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 109.5)), 5.5, accuracy: 0.001)
    }

    func testTheRunHeGaveUpToStartAgainIsNotAPass() {
        var judge = timed(threeBars(third: 64))
        _ = judge.strike(60, at: 104)
        _ = judge.strike(60, at: 112)
        XCTAssertEqual(judge.green, ["a"])
        XCTAssertEqual(judge.advance(to: 116.2), [], "the loop he left would have come round here")
        _ = judge.strike(62, at: 116)
        _ = judge.strike(64, at: 120)
        XCTAssertEqual(judge.advance(to: 124.2).map(\.verdict.share), [1])
        XCTAssertEqual(judge.passNumber(at: 124.2), 2)
    }

    func testAChordThatOpensTheSectionStartsItAgainWhicheverKeyLandsFirst() {
        let opening = [Fixtures.note("a", 60, 0, 1), Fixtures.note("low", 48, 0, 1)]
        var judge = timed(opening + [Fixtures.note("b", 62, 4, 2), Fixtures.note("low2", 48, 4, 2)])
        _ = judge.strike(61, at: 104)
        _ = judge.strike(48, at: 108)
        XCTAssertEqual(judge.green, ["low2"], "written in bar 2 as well, so by itself it is bar 2")
        _ = judge.strike(60, at: 108.01)
        XCTAssertEqual(judge.green, ["a", "low"])
    }

    /// Bars 1 and 2 of the 11-30 lesson on repeat at 60, with the keys Sam struck that night (MIDI capture,
    /// 20:45:51 to 20:46:15). Twice he fumbled bar 2, sat a bar out and came back in on bar 1 where the loop
    /// had bar 2, and nothing turned green.
    func testSamsKeysOnTheNightHeCameBackInABarAfterTheLoopCameRound() {
        var first = favoriteThings()
        play([(14.453, 40), (15.481, 50), (15.484, 59), (15.485, 55), (17.475, 42)], on: &first)
        XCTAssertEqual(first.green, ["e", "d", "g", "b", "fs"])
        play([(19.546, 57), (19.549, 61), (19.559, 52), (23.456, 40)], on: &first)
        XCTAssertEqual(first.green, ["e"], "the voicing of bar 2 came a beat late, and the E a bar after the top is the start")
        play([(24.450, 55), (24.453, 50), (24.453, 59)], on: &first)
        XCTAssertEqual(first.green, ["e", "d", "g", "b"])

        var second = favoriteThings()
        play([(26.436, 40), (27.387, 50), (27.391, 55), (27.394, 59), (29.445, 42)], on: &second)
        play([(30.511, 52), (30.540, 61), (30.681, 57), (31.879, 57), (31.888, 61)], on: &second)
        play([(32.270, 57), (32.273, 61), (32.274, 52), (35.450, 40)], on: &second)
        XCTAssertEqual(second.green, ["e"], "after three tries at the voicing of bar 2")
        play([(36.417, 50), (36.428, 55), (36.430, 59), (38.518, 42)], on: &second)
        XCTAssertEqual(second.green, ["e", "d", "g", "b", "fs"])
    }

    func testHisFirstNotesOnAnyBeatAfterAMissStartTheMusicAgainThere() throws {
        var judge = timed()
        _ = judge.strike(61, at: 104)
        _ = judge.strike(60, at: 106.02)
        XCTAssertEqual(judge.green, ["a"], "beat 3 of the loop's bar 1 is his One now")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 106.5)), 0.5, accuracy: 0.001)
        _ = judge.strike(62, at: 110)
        XCTAssertEqual(judge.green, ["a", "b"])
        XCTAssertEqual(judge.advance(to: 114.2).map(\.verdict.share), [1])
        XCTAssertEqual(judge.passNumber(at: 114.2), 2)
    }

    func testHisFirstNotesOnAnotherBeatAfterBeatsHePlayedRightAreOnlyAWrongNote() throws {
        var judge = timed([Fixtures.note("a", 60, 0, 1), Fixtures.note("a2", 64, 1, 1), Fixtures.note("b", 62, 4, 2)])
        _ = judge.strike(60, at: 104)
        _ = judge.strike(64, at: 105)
        _ = judge.strike(60, at: 106)
        XCTAssertEqual(judge.green, ["a", "a2"])
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 106.5)), 2.5, accuracy: 0.001)
    }

    func testComingInOnAnotherBeatStartsThePassOnThatBeat() throws {
        var judge = timed()
        _ = judge.advance(to: 109)
        _ = judge.strike(60, at: 109.03)
        XCTAssertEqual(judge.green, ["a"], "a bar and a beat after the count-in ended")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 109.5)), 0.5, accuracy: 0.001)
        _ = judge.strike(62, at: 113)
        XCTAssertEqual(judge.advance(to: 117.2).map(\.verdict.share), [1])
    }

    func testTheKeysOfTheRunHeLeftLightNothingOnceHeStartsAgain() {
        var judge = timed([Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 4, 2), Fixtures.note("x", 65, 7, 2)])
        _ = judge.strike(60, at: 104)
        _ = judge.strike(62, at: 108)
        XCTAssertEqual(judge.advance(to: 112.2).count, 1)
        _ = judge.strike(65, at: 112)
        _ = judge.strike(60, at: 112.95)
        XCTAssertEqual(judge.green, [], "the wrong key a beat ago is not the last beat of a time through he never played")
        _ = judge.advance(to: 113.05)
        XCTAssertEqual(judge.green, ["a"])
    }

    /// Bars 9 to 12 of the 11-30 lesson on repeat at 60, with the keys Sam struck that night (MIDI capture,
    /// 22:59:57 to 23:00:15). He played bar 9 five times, each time on a click. The first two began on the
    /// loop's One and were marked. The next three began on its beat 3, beat 2 and beat 3, and nothing turned
    /// green, though the third and the fifth had every note right.
    func testSamsKeysOnTheNightHeCameBackInOnAnotherBeatOfTheBar() {
        var judge = favoriteThingsFromBar9()
        play([(316.958, 45), (317.944, 57), (317.955, 60), (317.957, 52)], on: &judge)
        XCTAssertEqual(judge.green, ["a2", "e3", "c4"], "an A where the G is written")
        play([(319.990, 45), (321.005, 52), (321.014, 60), (321.057, 57)], on: &judge)
        XCTAssertEqual(judge.green, ["a2", "e3", "c4"])
        play([(324.979, 45), (325.976, 55), (325.989, 60), (325.997, 52)], on: &judge)
        XCTAssertEqual(judge.green, ["a2", "e3", "g3", "c4"], "five beats after the last start, on beat 3 of the loop's bar 10")
        play([(329.905, 45), (331.034, 52), (331.037, 57), (331.044, 60), (331.496, 55)], on: &judge)
        XCTAssertEqual(judge.green, ["a2", "e3", "c4"], "the A again, and the G half a beat late")
        play([(333.950, 45), (334.967, 52), (334.974, 55), (334.975, 60)], on: &judge)
        XCTAssertEqual(judge.green, ["a2", "e3", "g3", "c4"])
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
