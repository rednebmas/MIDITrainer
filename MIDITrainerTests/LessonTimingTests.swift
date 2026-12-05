import XCTest
@testable import MIDITrainer

final class LessonTimingTests: XCTestCase {
    private typealias Fixtures = LessonFixtures

    private let loop = LessonLoop(tempo: 120, beatsPerBar: 3, length: 12, startingAt: 100)

    func testTheFirstOneComesOneBarAfterTheStart() {
        XCTAssertEqual(loop.firstOne, 101.5)
        XCTAssertEqual(loop.loopBeat(at: 100), -3)
        XCTAssertEqual(loop.pass(atLoopBeat: -0.5), -1)
        XCTAssertEqual(loop.pass(atLoopBeat: 0), 0)
        XCTAssertEqual(loop.time(ofLoopBeat: 12), 107.5)
    }

    func testARepeatBeginsOnTheNextOneWithNoGap() {
        XCTAssertEqual(loop.pass(atLoopBeat: 11.99), 0)
        XCTAssertEqual(loop.pass(atLoopBeat: 12), 1)
        XCTAssertEqual(loop.sectionBeat(ofLoopBeat: 25), 1)
    }

    func testBarsOnRepeatAreCountedFromTheirOwnFirstBeat() {
        let bars = LessonLoop(tempo: 60, beatsPerBar: 3, firstBeat: 6, length: 6, startingAt: 0)
        XCTAssertEqual(bars.sectionBeat(ofLoopBeat: 7), 7)
        XCTAssertEqual(bars.sectionBeat(ofLoopBeat: 5), 11)
    }

    func testAKeyJustBeforeTheOneBelongsToBothPasses() {
        var hits = LessonHits()
        for (midi, beat) in [(60, 0.02), (62, 11.8), (64, 12.1), (65, 13)] {
            hits.strike(midi: midi, at: loop.time(ofLoopBeat: beat))
        }
        let first = hits.played(inPass: 0, of: loop, window: 0.1)
        XCTAssertEqual(first.map(\.midi), [60, 62, 64])
        XCTAssertEqual(first[2].beat ?? 0, 12.1, accuracy: 1e-9)
        let second = hits.played(inPass: 1, of: loop, window: 0.1)
        XCTAssertEqual(second.map(\.midi), [62, 64, 65])
        XCTAssertEqual(second[0].beat ?? 0, -0.2, accuracy: 1e-9)
    }

    func testKeysFromTheCountInAreNotInAnyPass() {
        var hits = LessonHits()
        hits.strike(midi: 60, at: loop.time(ofLoopBeat: -2))
        XCTAssertEqual(hits.played(inPass: 0, of: loop, window: 0.1), [])
        XCTAssertFalse(hits.hasBegun(pass: 0, of: loop, window: 0.1))
    }

    func testAKeyIsPlacedOnWhereverTheLoopNowStarts() {
        var hits = LessonHits()
        hits.strike(midi: 60, at: loop.time(ofLoopBeat: 3))
        let later = loop.delayed(byBeats: 3)
        XCTAssertEqual(later.firstOne, 103)
        XCTAssertEqual(hits.played(inPass: 0, of: later, window: 0.1).first?.beat ?? -1, 0, accuracy: 1e-9)
        XCTAssertTrue(hits.hasBegun(pass: 0, of: later, window: 0.1))
    }

    func testTheCountInClicksEveryBeatWhateverIsSilencedAfterIt() {
        var settings = MetronomeSettings()
        settings.patterns[3] = [false, true, true]
        let track = ClickTrack(loop: loop, settings: settings)
        XCTAssertEqual((0..<9).map { track.click(at: $0)?.kind }, [.one, .beat, .beat, nil, .beat, .beat, nil, .beat, .beat])
        XCTAssertEqual(track.click(at: 4)?.time, 102)
    }

    func testEighthNotesClickBetweenTheBeats() {
        var settings = MetronomeSettings()
        settings.clicksPerBeat = 2
        let track = ClickTrack(loop: loop, settings: settings)
        XCTAssertEqual((0..<4).map { track.click(at: $0)?.kind }, [.one, .offbeat, .beat, .offbeat])
        XCTAssertEqual(track.click(at: 1)?.time, 100.25)
    }

    func testTheTestsSilenceTheClickAfterTheCountIn() {
        func levels(_ test: MetronomeSettings.Test, bars: Int) -> [Double] {
            var settings = MetronomeSettings()
            settings.test = test
            let track = ClickTrack(loop: loop, settings: settings)
            return (0..<bars).map { track.click(at: 3 + $0 * 3)?.level ?? 0 }
        }
        XCTAssertEqual(levels(.countIn, bars: 2), [0, 0])
        XCTAssertEqual(levels(.dropout, bars: 6), [1, 1, 0, 0, 1, 1])
        XCTAssertEqual(levels(.fading, bars: 6), [1, 0.75, 0.5, 0.25, 0, 0])
        XCTAssertEqual(ClickTrack(loop: loop, settings: MetronomeSettings()).click(at: 0)?.level, 1)
    }

    func testTheMetronomeByItselfHasNoCountIn() {
        var settings = MetronomeSettings()
        settings.patterns[2] = [true, false]
        let track = ClickTrack(freeRunningFrom: 10, tempo: 60, beatsPerBar: 2, settings: settings)
        XCTAssertEqual((0..<4).map { track.click(at: $0)?.kind }, [.one, nil, .one, nil])
        XCTAssertEqual(track.click(at: 2)?.time, 12)
    }

    func testAnotherTempoLeavesTheLoopOnTheBeatItIsOn() {
        let slower = loop.retimed(to: 60, at: 103.25)
        XCTAssertEqual(loop.loopBeat(at: 103.25), 3.5)
        XCTAssertEqual(slower.loopBeat(at: 103.25), 3.5, accuracy: 1e-9)
        XCTAssertEqual(slower.time(ofLoopBeat: 4), 103.75, accuracy: 1e-9, "the half beat left takes twice as long")
        XCTAssertEqual(slower.tempo, 60)
        XCTAssertEqual(loop.retimed(to: 60, at: 100.5).loopBeat(at: 100.5), -2, accuracy: 1e-9, "in the count-in too")
    }

    func testKeysStayOnTheBeatsTheyWereStruckOnWhenTheTempoChanges() {
        var hits = LessonHits()
        hits.strike(midi: 60, at: loop.time(ofLoopBeat: 1.02))
        let slower = loop.retimed(to: 60, at: loop.time(ofLoopBeat: 2))
        hits.move(from: loop, to: slower)
        XCTAssertEqual(hits.played(inPass: 0, of: slower, window: 0.1).first?.beat ?? -1, 1.02, accuracy: 1e-9)
    }

    func testAnotherTempoLeavesTheClickOnTheBeatItIsOn() {
        let old = ClickTrack(freeRunningFrom: 10, tempo: 80, beatsPerBar: 4, settings: MetronomeSettings())
        let laidAgain = ClickTrack(freeRunningFrom: 10, tempo: 60, beatsPerBar: 4, settings: MetronomeSettings())
        let slower = laidAgain.keepingPlace(of: old, at: 40.5)
        XCTAssertEqual(old.firstClick(after: 40.5), 41)
        XCTAssertEqual(laidAgain.firstClick(after: 40.5), 31, "laid from where it started, the click would jump to another beat of the bar")
        XCTAssertEqual(slower.firstClick(after: 40.5), 41)
        XCTAssertEqual(old.time(ofClick: 41), 40.75)
        XCTAssertEqual(slower.time(ofClick: 41), 40.5 + 1.0 / 3, accuracy: 1e-9, "a third of a beat was left, and it is a slower beat")
        XCTAssertEqual(slower.time(ofClick: 42) - slower.time(ofClick: 41), 1, accuracy: 1e-9)
        XCTAssertEqual(old.keepingPlace(of: old, at: 40.5).start, 10, accuracy: 1e-9, "with the same tempo nothing moves")
    }

    func testTheNextClickIsCountedInBeatsWhenTheClicksPerBeatChange() {
        var eighths = MetronomeSettings()
        eighths.clicksPerBeat = 2
        let quarters = ClickTrack(loop: loop, settings: MetronomeSettings())
        let halves = ClickTrack(loop: loop, settings: eighths)
        XCTAssertEqual(halves.firstClick(fromBeat: quarters.beat(ofClick: 5)), 10)
        XCTAssertEqual(quarters.firstClick(fromBeat: halves.beat(ofClick: 7)), 4, "the offbeat after beat 3 is followed by beat 4")
    }

    func testClickDistanceIsTheTypicalGapOfTheNotesThatCounted() {
        let notes = [Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 62, 1, 1), Fixtures.note("c", 64, 2, 1)]
        let take = Fixtures.take(notes, [(60, 0.02), (62, 0.97), (64, 2.05), (65, 3)])
        let distance = ClickDistance(take: take, green: ["a", "b", "c"])
        XCTAssertEqual(distance?.typicalMs ?? 0, 30, accuracy: 1e-6)
        XCTAssertEqual(distance?.leadMs ?? 0, 20, accuracy: 1e-6)
        XCTAssertNil(ClickDistance(take: Fixtures.take(notes, [(60, nil)], clickOn: false), green: ["a"]))
    }
}
