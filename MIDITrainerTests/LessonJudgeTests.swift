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
        let first = take.bars.first?.beat ?? 0
        let loop = LessonLoop(tempo: 60, beatsPerBar: 4, firstBeat: first, length: Double(take.bars.count) * 4, startingAt: 100)
        return TimedJudge(loop: loop, take: take, verifier: WrittenNotesVerifier())
    }

    /// Two bars whose last note is half a beat before the loop comes round: the One of bar 1, then the "and" of
    /// 4 of bar 2. The first One is at 104, the last note at 111.5 and the loop comes round at 112.
    private func endingInTheLastHalfBeat() -> TimedJudge {
        timed([Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 7.5, 2)])
    }

    private func threeBars(third: Int) -> [LessonNote] {
        [Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 4, 2), Fixtures.note("c", third, 8, 3)]
    }

    /// Bars 1 and 2 of "My Favorite Things, in time" (the 11-30 lesson): a bass note on 1 and a voicing on 2,
    /// in three, at 60. The first One is at 2.45.
    private func favoriteThings() -> TimedJudge {
        let notes = [
            Fixtures.note("e", 40, 0, 1), Fixtures.note("d", 50, 1, 1), Fixtures.note("g", 55, 1, 1), Fixtures.note("b", 59, 1, 1),
            Fixtures.note("fs", 42, 3, 2), Fixtures.note("e3", 52, 4, 2), Fixtures.note("a", 57, 4, 2), Fixtures.note("cs", 61, 4, 2)
        ]
        var take = Fixtures.take(notes, [])
        take.beatsPerBar = 3
        take.bars = [Fixtures.bar(1, beat: 0, beats: 3), Fixtures.bar(2, beat: 3, beats: 3)]
        let loop = LessonLoop(tempo: 60, beatsPerBar: 3, length: 6, startingAt: -0.55)
        return TimedJudge(loop: loop, take: take, verifier: WrittenNotesVerifier())
    }

    /// Bars 1 to 4 of "Have Yourself a Merry Little Christmas" (the 12-05 lesson): the tune over chords in the
    /// left hand, bar 3 written as bar 1 is. A note's id is its key and its beat.
    private func merryLittleChristmas(bars count: Int, tempo: Double, firstOne: TimeInterval) -> TimedJudge {
        let tune: [(Int, Double)] = [
            (60, 0), (64, 1), (67, 2), (72, 3), (67, 4), (65, 4.5), (64, 5), (62, 5.5), (60, 6), (62, 7),
            (60, 8), (64, 9), (67, 10), (72, 11), (67, 12)
        ]
        let chords: [([Int], Double)] = [
            ([43, 48, 52], 0), ([45, 48, 52], 2), ([45, 48, 53], 4), ([43, 47, 53], 7),
            ([43, 48, 52], 8), ([45, 48, 52], 10), ([45, 48, 53], 12), ([45, 48, 53], 13), ([43, 47, 53], 14)
        ]
        let left = chords.flatMap { chord in chord.0.map { (midi: $0, beat: chord.1, staff: 1) } }
        let keys = tune.map { (midi: $0.0, beat: $0.1, staff: 0) } + left
        let notes = keys.filter { $0.beat < Double(count) * 4 }.map {
            Fixtures.note(id($0.midi, $0.beat), $0.midi, $0.beat, Int($0.beat / 4) + 1, staff: $0.staff)
        }
        var take = Fixtures.take(notes, [])
        take.tempo = tempo
        take.bars = (1...count).map { Fixtures.bar($0, beat: Double($0 - 1) * 4, beats: 4) }
        let loop = LessonLoop(tempo: tempo, beatsPerBar: 4, length: Double(count) * 4, startingAt: firstOne - 240 / tempo)
        return TimedJudge(loop: loop, take: take, verifier: WrittenNotesVerifier())
    }

    private func id(_ midi: Int, _ beat: Double) -> String {
        "\(midi)@\(beat)"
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

    func testAPassEndsTheMomentItsLastNotesAreDownAndTheNextStartsEmptyWithTheLoop() {
        var judge = timed()
        XCTAssertEqual(judge.strike(60, at: 104), [])
        XCTAssertEqual(judge.strike(62, at: 108).map(\.verdict.share), [1])
        XCTAssertEqual(judge.advance(to: 111.9), [])
        XCTAssertEqual(judge.green, ["a", "b"], "the notes stay green until the loop comes round")
        XCTAssertEqual(judge.advance(to: 112.11), [], "counted once")
        XCTAssertEqual(judge.green, [])
        XCTAssertEqual(judge.passNumber(at: 112.11), 2)
    }

    func testAPassEndingOnAChordEndsWhenTheLastKeyOfItIsDown() {
        var judge = timed([Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 4, 2), Fixtures.note("c", 65, 4, 2)])
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.strike(62, at: 108), [])
        XCTAssertEqual(judge.strike(65, at: 108.01).map(\.verdict.share), [1])
        XCTAssertEqual(judge.advance(to: 112.2), [])
    }

    func testAPassWhoseLastNoteHeMissedEndsWithTheLoop() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.strike(61, at: 108), [])
        XCTAssertEqual(judge.advance(to: 111.9), [])
        XCTAssertEqual(judge.advance(to: 112.2).map(\.verdict.share), [0.5])
    }

    func testOneHandAlonesTimeThroughEndsWhenThatHandsLastNotesAreDown() {
        let notes = [
            Fixtures.note("a", 60, 0, 1), Fixtures.note("low", 48, 0, 1, staff: 1),
            Fixtures.note("low2", 50, 5, 2, staff: 1), Fixtures.note("b", 62, 7, 2)
        ]
        var left = timed(notes)
        _ = left.strike(48, at: 104)
        XCTAssertEqual(left.strike(50, at: 109).count, 1, "the left hand alone is done on beat 2 of bar 2")
        var both = timed(notes)
        _ = both.strike(60, at: 104)
        _ = both.strike(48, at: 104)
        XCTAssertEqual(both.strike(50, at: 109), [], "with both hands the tune's last note is still to come")
        XCTAssertEqual(both.strike(62, at: 111).map(\.verdict.share), [1])
    }

    func testATimeThroughWithNothingPlayedIsNotAPass() {
        var judge = timed()
        XCTAssertEqual(judge.advance(to: 113), [])
        _ = judge.strike(60, at: 111.95)
        XCTAssertEqual(judge.advance(to: 113), [], "a key just ahead of the next One belongs to the pass it leads into")
        XCTAssertEqual(judge.strike(62, at: 116).map(\.verdict.share), [1])
    }

    func testATimeThroughHeSitsOutAfterAPassThatEndsInItsLastHalfBeatIsNotAPass() {
        var judge = endingInTheLastHalfBeat()
        var results = judge.strike(60, at: 104)
        results += judge.strike(62, at: 111.5)
        XCTAssertEqual(results.map(\.verdict.share), [1])
        results += judge.advance(to: 112.2)
        results += judge.advance(to: 120.2)
        XCTAssertNil(judge.beat(at: 121), "he played nothing in it, so the loop waits for him")
        results += judge.advance(to: 128.2)
        XCTAssertEqual(results.map(\.verdict.share), [1], "the last note of the pass before is no key of the next time through")
        var streak = CleanStreak()
        results.forEach { _ = streak.take(clean: $0.verdict.share == 1, goal: 3) }
        XCTAssertEqual(streak.count, 1, "the streak he had stands")
    }

    func testPlayingOnAfterAPassThatEndsInItsLastHalfBeatIsJudgedAsEver() {
        var judge = endingInTheLastHalfBeat()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(62, at: 111.5)
        XCTAssertEqual(judge.strike(60, at: 112.03), [])
        XCTAssertEqual(judge.advance(to: 112.2), [])
        XCTAssertEqual(judge.green, ["a"], "the first beat of the next time through counts")
        XCTAssertEqual(judge.strike(62, at: 119.5).map(\.verdict.share), [1])
    }

    func testOnlyTheFirstNoteOfTheNextTimeThroughIsStillAShortPass() {
        var judge = endingInTheLastHalfBeat()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(62, at: 111.5)
        _ = judge.strike(60, at: 112)
        XCTAssertEqual(judge.advance(to: 112.2), [])
        XCTAssertEqual(judge.advance(to: 120.2).map(\.verdict.share), [0.5])
    }

    func testOneWrongKeyOnTheFirstBeatIsStillAPassHePlayedBadly() {
        var early = timed()
        _ = early.strike(61, at: 103.95)
        XCTAssertEqual(early.advance(to: 112.2).map(\.verdict.share), [0], "a little ahead of the One is on the first beat")
        var before = timed()
        _ = before.strike(60, at: 104)
        XCTAssertEqual(before.strike(62, at: 108).count, 1)
        _ = before.strike(61, at: 111.6)
        _ = before.advance(to: 112.2)
        XCTAssertEqual(before.advance(to: 120.2), [], "a wrong key before the first beat, and nothing after it, is no time through")
    }

    func testAPassHePlayedBadlyIsStillAPass() {
        var judge = timed()
        _ = judge.strike(61, at: 104)
        XCTAssertEqual(judge.advance(to: 112.2).map(\.verdict.share), [0])
    }

    func testStoppingAfterTheLastNoteCountsThePass() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        _ = judge.strike(61, at: 108)
        XCTAssertEqual(judge.finish(at: 108.05).map(\.leftAtBar), [2], "the last note could still be struck, so he left it")
        let ended = judge.finish(at: 109)
        XCTAssertEqual(ended.map(\.verdict.share), [0.5])
        XCTAssertEqual(ended.map(\.leftAtBar), [nil], "a pass, played to its end")
        XCTAssertEqual(judge.finish(at: 109.5), [], "counted once")
    }

    func testStoppingPartwayLeavesTheTimeThroughAtTheBarTheMusicIsOn() {
        var judge = timed(threeBars(third: 64))
        _ = judge.strike(60, at: 104)
        _ = judge.strike(61, at: 108)
        let left = judge.finish(at: 110.5)
        XCTAssertEqual(left.map(\.leftAtBar), [2])
        XCTAssertEqual(left.first?.verdict.green, ["a"], "judged on what he had played")
        XCTAssertEqual(left.first?.take.played.map(\.midi), [60, 61])
    }

    func testPlayingTheStartAgainHandsBackTheRunHeLeft() {
        var judge = timed(threeBars(third: 64))
        XCTAssertEqual(judge.strike(60, at: 104), [])
        let left = judge.strike(60, at: 112)
        XCTAssertEqual(left.map(\.leftAtBar), [3], "he sat bar 2 out and played the start where bar 3 is")
        XCTAssertEqual(left.first?.take.played.map(\.midi), [60], "without the key that started it again")
        XCTAssertEqual(left.first?.verdict.share ?? 0, 1.0 / 3, accuracy: 0.001)
        _ = judge.strike(62, at: 116)
        let ended = judge.strike(64, at: 120)
        XCTAssertEqual(ended.map(\.verdict.share), [1])
        XCTAssertEqual(ended.map(\.leftAtBar), [nil])
    }

    func testStartingAgainTwiceHandsBackEachRunHeLeft() {
        var judge = timed(threeBars(third: 64))
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.strike(60, at: 112).count, 1)
        let left = judge.strike(60, at: 120)
        XCTAssertEqual(left.map(\.leftAtBar), [3])
        XCTAssertEqual(left.first?.take.played.map(\.midi), [60], "only the keys since he last started again")
    }

    func testATimeThroughHeHasNotComeInOnIsNotOneHeLeft() {
        var counting = timed()
        XCTAssertEqual(counting.finish(at: 102), [], "stopped in the count-in")
        var waiting = timed()
        _ = waiting.advance(to: 110)
        XCTAssertEqual(waiting.finish(at: 110), [], "the click ran and he never came in")
        var done = timed()
        _ = done.strike(60, at: 104)
        XCTAssertEqual(done.strike(62, at: 108).count, 1)
        XCTAssertEqual(done.finish(at: 110), [], "the pass had ended for him")
        _ = done.advance(to: 113)
        XCTAssertEqual(done.finish(at: 114), [], "and he played nothing of the next")
    }

    func testTheLastNoteOfOneTimeThroughIsNotARunHeLeftInTheNext() {
        var judge = timed([Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 7.5, 2)])
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.strike(62, at: 111.5).map(\.verdict.share), [1])
        _ = judge.advance(to: 112.2)
        XCTAssertEqual(judge.finish(at: 113), [], "the key half a beat before the top was the end of the pass before")
    }

    func testOneRightNoteIsEnoughToHaveComeIn() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.finish(at: 104.5).map(\.leftAtBar), [1])
    }

    func testComingInABarLateStartsThePassOnThatBar() {
        var judge = timed()
        XCTAssertEqual(judge.advance(to: 107), [])
        _ = judge.strike(60, at: 108.03)
        XCTAssertEqual(judge.green, ["a"], "his first note is the start, a bar after the count-in ended")
        XCTAssertEqual(judge.strike(62, at: 112).map(\.verdict.share), [1])
        XCTAssertEqual(judge.green, ["a", "b"])
        XCTAssertEqual(judge.advance(to: 116.2), [])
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
        XCTAssertEqual(judge.strike(62, at: 108).count, 1)
        XCTAssertEqual(judge.advance(to: 112.2), [])
        XCTAssertEqual(judge.advance(to: 120.2), [], "he sat the second time through out")
        _ = judge.advance(to: 123)
        _ = judge.strike(60, at: 124.02)
        XCTAssertEqual(judge.green, ["a"])
        XCTAssertEqual(judge.strike(62, at: 128).map(\.verdict.share), [1])
    }

    func testOnceHeIsInTheLoopNeverWaits() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.strike(62, at: 108).count, 1)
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
        XCTAssertEqual(judge.strike(62, at: 112).map(\.verdict.share), [1])
        XCTAssertEqual(judge.green, ["a", "b"])
        XCTAssertEqual(judge.advance(to: 116.2), [])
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
        XCTAssertEqual(judge.strike(64, at: 120).map(\.verdict.share), [1])
        XCTAssertEqual(judge.advance(to: 124.2), [])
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

        var other = timed(opening + [Fixtures.note("b", 62, 4, 2), Fixtures.note("low2", 48, 4, 2)])
        _ = other.strike(61, at: 104)
        _ = other.strike(60, at: 108)
        XCTAssertEqual(other.green, [], "half of the chord is a wrong note and no more")
        _ = other.strike(48, at: 108.01)
        XCTAssertEqual(other.green, ["a", "low"])
    }

    /// Bars 1, 14 and 15 of "Jingle Bells, the verse" (the 12-01 lesson), as Sam played 14 and 15 that night
    /// (MIDI capture, 20:55:05 to 20:55:11): his left hand kept striking the low G of bar 1 where a D is
    /// written, and on the One of bar 15 that one key sent him back to the top, two bars from the end.
    func testOneKeyOfTheChordThatOpensTheSectionNeverStartsItAgain() throws {
        var judge = timed([
            Fixtures.note("d4", 62, 0, 1), Fixtures.note("g2", 43, 0, 1, staff: 1),
            Fixtures.note("d5", 74, 4, 2), Fixtures.note("d3", 50, 4, 2, staff: 1),
            Fixtures.note("e5", 76, 8, 3), Fixtures.note("d3b", 50, 8, 3, staff: 1), Fixtures.note("d5b", 74, 9, 3)
        ])
        play([(104, 62), (104.01, 43), (108, 74), (108.09, 43), (111.98, 76), (112.03, 43)], on: &judge)
        XCTAssertEqual(judge.green, ["d4", "g2", "d5", "e5"], "the low G is a wrong note in bar 3, and no more")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 112.5)), 8.5, accuracy: 0.001)
        XCTAssertEqual(judge.strike(74, at: 113).map(\.leftAtBar), [nil], "and the pass ends on its last note")
    }

    /// Bars 1 to 3 of "Jingle Bells, the verse": bar 3 opens as bar 1 does. The first notes struck where they
    /// are written again are bar 3, and so is every key after them.
    func testAKeyAfterTheFirstNotesWhereTheyAreWrittenAgainNeverStartsTheMusicAgain() throws {
        var judge = timed([
            Fixtures.note("d4", 62, 0, 1), Fixtures.note("g2", 43, 0, 1), Fixtures.note("e4", 64, 4, 2),
            Fixtures.note("d4b", 62, 8, 3), Fixtures.note("g2b", 43, 8, 3), Fixtures.note("b4", 71, 9, 3)
        ])
        play([(104, 62), (104.01, 43), (112, 62), (112.01, 43)], on: &judge)
        XCTAssertEqual(judge.strike(71, at: 113).map(\.leftAtBar), [nil], "bar 3 to its last note, after sitting bar 2 out")
        XCTAssertEqual(judge.green, ["d4", "g2", "d4b", "g2b", "b4"])
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 113.5)), 9.5, accuracy: 0.001)
    }

    func testPastTheSecondBarTheStartAgainTakesABarOfSilenceFirst() throws {
        var playing = timed(threeBars(third: 64))
        _ = playing.strike(60, at: 104)
        _ = playing.strike(61, at: 110)
        XCTAssertEqual(playing.strike(60, at: 112), [], "he struck a key two beats before, so this is a wrong note in bar 3")
        XCTAssertEqual(try XCTUnwrap(playing.beat(at: 112.5)), 8.5, accuracy: 0.001)

        var rested = timed(threeBars(third: 64))
        _ = rested.strike(60, at: 104)
        _ = rested.strike(61, at: 107)
        XCTAssertEqual(rested.strike(60, at: 112).map(\.leftAtBar), [3], "nothing for the whole of bar 2")
    }

    func testARestCountsFromAfterTheFirstBeatOfTheBarBefore() throws {
        let notes = threeBars(third: 64) + [Fixtures.note("b2", 65, 6, 2)]
        var mistaken = timed(notes)
        _ = mistaken.strike(60, at: 104)
        _ = mistaken.strike(61, at: 108.05)
        XCTAssertEqual(mistaken.strike(60, at: 112).map(\.leftAtBar), [3], "a wrong key on the One of bar 2, then nothing where a note is written")

        var playing = timed(notes)
        _ = playing.strike(60, at: 104)
        _ = playing.strike(61, at: 109)
        XCTAssertEqual(playing.strike(60, at: 112), [], "a key on the second beat of bar 2 is him still playing")
        XCTAssertEqual(try XCTUnwrap(playing.beat(at: 112.5)), 8.5, accuracy: 0.001)
    }

    func testSilenceUnderANoteHeldForTheBarIsNoRest() throws {
        var judge = timed(threeBars(third: 64))
        _ = judge.strike(60, at: 104)
        _ = judge.strike(61, at: 108)
        XCTAssertEqual(judge.strike(60, at: 112), [], "bar 2 is one note: a wrong key for it and then the first note are two wrong notes")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 112.5)), 8.5, accuracy: 0.001)
    }

    func testAHandHeIsLeavingOutIsNotWaitedFor() throws {
        let notes = [
            Fixtures.note("a", 60, 0, 1), Fixtures.note("low", 48, 0, 1, staff: 1),
            Fixtures.note("b", 62, 4, 2), Fixtures.note("low2", 50, 4, 2, staff: 1)
        ]
        var alone = timed(notes)
        _ = alone.strike(48, at: 104)
        _ = alone.strike(48, at: 108)
        XCTAssertEqual(alone.green, ["low"], "the left hand alone: its first note where bar 2 is written is the start")
        XCTAssertEqual(try XCTUnwrap(alone.beat(at: 108.5)), 0.5, accuracy: 0.001)

        var together = timed(notes + [Fixtures.note("a2", 64, 1, 1)])
        _ = together.strike(60, at: 104)
        _ = together.strike(48, at: 104.01)
        _ = together.strike(48, at: 108)
        XCTAssertEqual(try XCTUnwrap(together.beat(at: 108.5)), 4.5, accuracy: 0.001, "both hands: one key of the first notes is only a wrong note")
        _ = together.strike(60, at: 108.01)
        XCTAssertEqual(together.green, ["a", "low"])
        XCTAssertEqual(try XCTUnwrap(together.beat(at: 108.5)), 0.5, accuracy: 0.001)
    }

    func testTheHandHePlayedTheTimeThroughBeforeIsTheOneHeIsPlaying() throws {
        var judge = timed([
            Fixtures.note("a", 60, 0, 1), Fixtures.note("low", 48, 0, 1, staff: 1),
            Fixtures.note("b", 62, 4, 2), Fixtures.note("low2", 50, 4, 2, staff: 1)
        ])
        play([(104, 48), (108, 50), (116, 48)], on: &judge)
        XCTAssertEqual(judge.green, ["low"], "he sat bar 1 out the second time through, and the left hand's first note is the start")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 116.5)), 0.5, accuracy: 0.001)
    }

    /// The left hand alone on bars 1 and 2 at 60, with the keys Sam struck on 2026-12-03 (MIDI capture,
    /// 22:00:43 to 22:00:57). He went over the last chord, rested, and played the first chord on the One of
    /// bar 2. Nothing turned green: the first notes had the tune's C among them, which he was not playing.
    func testSamsLeftHandAloneStartsTheMusicAgainOnItsFirstChord() throws {
        var judge = merryLittleChristmas(bars: 2, tempo: 60, firstOne: 43.216)
        play([(43.229, 43), (43.238, 52), (43.242, 48), (45.247, 45), (45.248, 48), (45.250, 52)], on: &judge)
        play([(47.223, 45), (47.226, 53), (47.228, 48), (49.247, 47), (49.249, 53), (49.250, 43)], on: &judge)
        play([(50.429, 47), (50.435, 43), (50.436, 53), (50.643, 43), (50.647, 53), (50.650, 47)], on: &judge)
        play([(50.853, 43), (50.854, 53), (50.855, 47), (51.046, 53), (51.049, 47), (51.051, 43)], on: &judge)
        play([(51.253, 47), (51.256, 53), (51.260, 43), (55.164, 43), (55.167, 48), (55.171, 52)], on: &judge)
        _ = judge.advance(to: 55.3)
        XCTAssertEqual(judge.green, [id(43, 0), id(48, 0), id(52, 0)], "his first chord on the One of bar 2 is the start")
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 55.716)), 0.5, accuracy: 0.001)
        play([(57.254, 52), (57.265, 45), (57.266, 48)], on: &judge)
        XCTAssertEqual(judge.green.count, 6, "and the chord on 3 is the one after it")
    }

    /// Bars 1 to 4 at 50 with both hands, with the keys Sam struck on 2026-12-03 (MIDI capture, 23:16:48 to
    /// 23:17:04). He played the wrong chord on the One of bar 3, stopped, and played the start on the One of
    /// bar 4. It was not followed: the wrong chord was a key struck in the bar before.
    func testSamsStartAfterAWrongChordOnTheOneAndARestToTheNextBarIsFollowed() throws {
        var judge = merryLittleChristmas(bars: 4, tempo: 50, firstOne: 48.549)
        play([(48.588, 43), (48.595, 52), (48.599, 60), (48.610, 48), (49.793, 64)], on: &judge)
        play([(50.950, 48), (50.955, 52), (50.966, 45), (50.972, 67), (52.112, 72)], on: &judge)
        play([(53.298, 53), (53.300, 48), (53.308, 67), (53.312, 45), (53.895, 65), (54.547, 64)], on: &judge)
        play([(55.151, 62), (55.807, 60), (56.951, 47), (56.952, 53), (56.958, 43), (56.971, 62)], on: &judge)
        play([(58.188, 53), (58.197, 48), (58.200, 60), (58.205, 45)], on: &judge)
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 58.749)), 8.5, accuracy: 0.001, "the wrong chord is bar 3")
        play([(62.999, 52), (63.004, 43), (63.005, 60)], on: &judge)
        XCTAssertEqual(judge.strike(48, at: 63.006).map(\.leftAtBar), [4], "the key that completes the first notes, on the One of bar 4")
        XCTAssertEqual(judge.green, [id(60, 0), id(43, 0), id(48, 0), id(52, 0)])
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 63.549)), 0.5, accuracy: 0.001)
        _ = judge.strike(64, at: 64.206)
        XCTAssertTrue(judge.green.contains(id(64, 1)), "and the E on 2 is the tune's second note")
    }

    func testOnBarsOnRepeatTheSecondBarIsTheSecondOfThose() throws {
        var judge = timed([Fixtures.note("a", 60, 16, 5), Fixtures.note("b", 62, 20, 6), Fixtures.note("c", 64, 24, 7)])
        _ = judge.strike(61, at: 104)
        _ = judge.strike(61, at: 107)
        _ = judge.strike(60, at: 108)
        XCTAssertEqual(judge.green, ["a"], "bar 6 is the second bar he is playing, so the start is followed at once")
        _ = judge.strike(61, at: 115)
        _ = judge.strike(60, at: 116)
        XCTAssertEqual(try XCTUnwrap(judge.beat(at: 116.5)), 24.5, accuracy: 0.001, "bar 7 is the third, where a key a beat before makes it a wrong note")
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

    func testAnotherTempoMidwayLeavesTheMusicOnItsBeatAndTheTimeThroughIsOneHeLeft() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        let left = judge.retime(to: 120, at: 106)
        XCTAssertEqual(left.map(\.leftAtBar), [1], "it was not held to one tempo, so it is no pass")
        XCTAssertEqual(left.first?.take.tempo, 60, "and is kept at the tempo he played it at")
        XCTAssertEqual(judge.beat(at: 106) ?? -1, 2, accuracy: 1e-9)
        XCTAssertEqual(judge.green, ["a"], "what he had right stays green")
        XCTAssertEqual(judge.strike(62, at: 107), [], "bar 2 comes after two of the faster beats, and still turns green")
        XCTAssertEqual(judge.green, ["a", "b"])
        XCTAssertEqual(judge.advance(to: 109.2), [], "the loop comes round at 109, and the rest of that time through is no pass either")
        XCTAssertEqual(judge.passNumber(at: 109.2), 2)
        XCTAssertEqual(judge.finish(at: 109.2), [], "nor is it left a second time")
    }

    func testTheTimeThroughAfterAnotherTempoIsAPassAtThatTempo() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        _ = judge.retime(to: 120, at: 106)
        _ = judge.advance(to: 109.2)
        _ = judge.strike(60, at: 109.08)
        XCTAssertEqual(judge.green, ["a"], "the window is as long as it was, though it is more of a faster beat")
        let passed = judge.strike(62, at: 111.02)
        XCTAssertEqual(passed.map(\.verdict.share), [1])
        XCTAssertEqual(passed.map(\.leftAtBar), [nil])
        XCTAssertEqual(passed.first?.take.tempo, 120)
    }

    func testAnotherTempoBeforeHeHasPlayedInATimeThroughLeavesItAPass() {
        var judge = timed()
        XCTAssertEqual(judge.retime(to: 120, at: 102), [], "in the count-in there is nothing to leave")
        XCTAssertNil(judge.beat(at: 102))
        _ = judge.strike(60, at: 103)
        XCTAssertEqual(judge.strike(62, at: 105).map(\.verdict.share), [1], "the two beats of count-in left were faster ones")
    }

    func testAPassThatHadEndedBeforeTheTempoChangedIsNotLeft() {
        var judge = timed()
        _ = judge.strike(60, at: 104)
        XCTAssertEqual(judge.strike(62, at: 108).count, 1)
        XCTAssertEqual(judge.retime(to: 120, at: 110), [])
        XCTAssertEqual(judge.green, ["a", "b"])
    }

    func testAfterAnotherTempoTheStartPlayedAgainIsStillFollowed() {
        var judge = timed(threeBars(third: 65))
        _ = judge.strike(60, at: 104)
        _ = judge.retime(to: 120, at: 106)
        _ = judge.advance(to: 108.9)
        XCTAssertEqual(judge.strike(60, at: 109), [], "bar 2 went by unplayed, and bar 3 is where the faster loop puts it")
        XCTAssertEqual(judge.green, ["a"])
        XCTAssertEqual(judge.beat(at: 109) ?? -1, 0, accuracy: 1e-9, "the bar he struck the start in is the first")
    }

    func testWithTheClickOffAnotherTempoLeavesTheTimeThroughHeIsIn() {
        var judge = ordered()
        _ = judge.strike(60, at: 0)
        XCTAssertEqual(judge.retime(to: 120, at: 1), [], "nothing held him to the tempo")
        let passed = judge.strike(62, at: 2)
        XCTAssertEqual(passed.map(\.leftAtBar), [nil])
        XCTAssertEqual(passed.first?.take.tempo, 120)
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

    func testWithTheClickOffStoppingMidwayLeavesTheRunOnTheNextNoteHeHadToPlay() {
        var judge = ordered()
        XCTAssertEqual(judge.finish(at: 0), [], "he had played nothing")
        _ = judge.strike(60, at: 0)
        let left = judge.finish(at: 0)
        XCTAssertEqual(left.map(\.leftAtBar), [2])
        XCTAssertEqual(left.map(\.verdict.share), [0.5])
    }

    func testWithTheClickOffGoingBackToTheTopHandsBackTheRunHeLeft() {
        let notes = [
            Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 1, 1), Fixtures.note("c", 64, 2, 1),
            Fixtures.note("d", 65, 3, 1), Fixtures.note("e", 67, 4, 2), Fixtures.note("f", 72, 4, 2)
        ]
        var judge = OrderedJudge(take: Fixtures.take(notes, [], clickOn: false), verifier: WrittenNotesVerifier())
        for key in [60, 62, 64, 65, 61, 60, 62] {
            XCTAssertEqual(judge.strike(key, at: 0), [])
        }
        let left = judge.strike(64, at: 0)
        XCTAssertEqual(left.map(\.leftAtBar), [2], "he had played all of bar 1")
        XCTAssertEqual(left.first?.take.played.map(\.midi), [60, 62, 64, 65, 61])
        XCTAssertEqual(judge.passNumber(at: 0), 1, "a run he left is no pass")
        XCTAssertEqual(judge.green, ["a", "b", "c"])
    }

    func testWithTheClickOffAChordHeHadHalfPlayedKeepsHimOnItsBar() {
        let notes = [
            Fixtures.note("a", 60, 0, 1), Fixtures.note("low", 64, 2, 1), Fixtures.note("high", 67, 2, 1),
            Fixtures.note("d", 65, 4, 2), Fixtures.note("e", 72, 8, 3)
        ]
        var judge = OrderedJudge(take: Fixtures.take(notes, [], clickOn: false), verifier: WrittenNotesVerifier())
        _ = judge.strike(60, at: 0)
        _ = judge.strike(64, at: 0)
        let left = judge.finish(at: 0)
        XCTAssertEqual(left.map(\.leftAtBar), [1])
        XCTAssertEqual(left.first?.verdict.missedBars, [1, 2, 3])
        _ = judge.strike(67, at: 0)
        XCTAssertEqual(judge.finish(at: 0).map(\.leftAtBar), [2], "with the chord down, the next note is in bar 2")
    }

    func testWithTheClickOffARunWhereNothingCountedWasLeftOnTheFirstBar() {
        var judge = ordered()
        _ = judge.strike(61, at: 0)
        XCTAssertEqual(judge.finish(at: 0).map(\.leftAtBar), [1])
    }
}
