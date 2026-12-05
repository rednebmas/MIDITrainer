import XCTest
@testable import MIDITrainer

/// The written notes as the keyboard plays them for him. Two bars of four at 120, half a second a beat: the
/// count-in starts at 100 and the first One is at 102.
final class PlayAlongTrackTests: XCTestCase {
    private let loop = LessonLoop(tempo: 120, beatsPerBar: 4, length: 8, startingAt: 100)

    private func note(
        _ midi: Int, _ beat: Double, beats: Double = 1, grace: Bool = false, tied: Bool = false, played: Bool = true, staff: Int = 0
    ) -> LessonNote {
        LessonNote(
            id: "\(midi)@\(beat)", midi: midi, bar: Int(beat / 4) + 1, beat: beat, beats: beats, grace: grace, tied: tied,
            staff: staff, played: played, page: 1, rect: LessonRect(x: 0, y: 0, width: 0, height: 0)
        )
    }

    private func track(_ notes: [LessonNote], on loop: LessonLoop? = nil) throws -> PlayAlongTrack {
        try XCTUnwrap(PlayAlongTrack(notes: notes, on: loop ?? self.loop))
    }

    /// The strikes that sound among the first `count` places of the track.
    private func strikes(_ track: PlayAlongTrack, first count: Int) -> [KeyboardStrike] {
        (0..<count).compactMap(track.sound(at:))
    }

    private func assertTimes(_ strikes: [KeyboardStrike], _ expected: [TimeInterval], line: UInt = #line) {
        XCTAssertEqual(strikes.count, expected.count, line: line)
        for (strike, time) in zip(strikes, expected) {
            XCTAssertEqual(strike.time, time, accuracy: 1e-9, line: line)
        }
    }

    func testEachNoteIsStruckOnItsBeatTimeThroughAfterTimeThroughAndNothingInTheCountIn() throws {
        let track = try track([note(60, 0), note(64, 1.5, beats: 0.5), note(67, 4, beats: 2)])
        let heard = strikes(track, first: 9)
        assertTimes(heard, [102, 102.75, 104, 106, 106.75, 108])
        XCTAssertEqual(heard.map { $0.keys.map(\.midi) }, [[60], [64], [67], [60], [64], [67]])
        XCTAssertTrue(heard.allSatisfy { $0.time >= loop.firstOne }, "the count-in is the click's alone")
    }

    func testNotesWrittenOnOneBeatAreStruckTogetherWhicheverHandTheyAreIn() throws {
        let track = try track([note(64, 0), note(67, 0), note(48, 0, staff: 1), note(65, 2)])
        let heard = strikes(track, first: 4)
        XCTAssertEqual(heard.map { Set($0.keys.map(\.midi)) }, [[48, 64, 67], [65]])
        assertTimes(heard, [102, 103])
    }

    func testOnlyTheNotesThatAreHisToStrikeAreStruck() throws {
        let singer = note(72, 0, played: false)
        let track = try track([singer, note(60, 0), note(60, 4, tied: true), note(62, 6)])
        XCTAssertEqual(strikes(track, first: 6).map { $0.keys.map(\.midi) }, [[60], [62], [60], [62]])
        XCTAssertNil(PlayAlongTrack(notes: [singer], on: loop), "with nothing of his there is nothing to play")
    }

    func testANoteIsLetGoALittleBeforeItsWrittenEndSoTheKeyCanBeStruckAgain() throws {
        let track = try track([note(60, 0), note(60, 1, beats: 0.25), note(60, 2, beats: 4)])
        let seconds = strikes(track, first: 6).map { $0.keys[0].seconds }
        XCTAssertEqual(seconds.count, 3)
        XCTAssertEqual(seconds[0], 0.45, accuracy: 1e-9, "a tenth of a beat short of a beat")
        XCTAssertEqual(seconds[1], 0.09375, accuracy: 1e-9, "a quarter short, for a note shorter than that leaves")
        XCTAssertEqual(seconds[2], 1.95, accuracy: 1e-9)
    }

    func testATiedNoteIsHeldThroughItsTieAndNotStruckAgain() throws {
        let tied = [note(74, 2.5, beats: 0.5), note(74, 3, beats: 2, tied: true), note(74, 5, beats: 2, tied: true)]
        let track = try track(tied + [note(76, 7)])
        let heard = strikes(track, first: 4)
        XCTAssertEqual(heard.map { $0.keys.map(\.midi) }, [[74], [76]])
        XCTAssertEqual(heard[0].keys[0].seconds, (4.5 - 0.1) * 0.5, accuracy: 1e-9, "its own half beat and the four tied on to it")
    }

    func testAGraceNoteIsStruckJustAheadOfItsBeatAndLetGoForTheNoteItLeadsInto() throws {
        let track = try track([note(64, 0, beats: 4), note(67, 4, beats: 0.5, grace: true), note(69, 4, beats: 4)])
        let heard = strikes(track, first: 6)
        XCTAssertEqual(heard.map { $0.keys.map(\.midi) }, [[64], [67], [69]])
        assertTimes(heard, [102, 104 - 0.15 * 0.5, 104])
        XCTAssertLessThan(heard[1].keys[0].seconds, 0.15 * 0.5)
    }

    /// The slip notes of the 11-29 lesson open on a grace note, which he strikes before the One himself.
    func testAGraceNoteIntoTheFirstOneIsStruckJustAheadOfItEveryTimeThrough() throws {
        let track = try track([note(62, 0, beats: 0.5, grace: true), note(64, 0, beats: 4), note(71, 7)])
        let heard = strikes(track, first: 9)
        XCTAssertEqual(heard.map { $0.keys.map(\.midi) }, [[62], [64], [71], [62], [64], [71], [62]])
        assertTimes(Array(heard.prefix(4)), [102 - 0.075, 102, 105.5, 106 - 0.075])
        XCTAssertEqual(heard.filter { $0.time < loop.firstOne }.count, 1, "the one thing sent before the first One")
    }

    func testBarsOnRepeatAreCountedFromTheirOwnFirstBeat() throws {
        let bars = LessonLoop(tempo: 120, beatsPerBar: 4, firstBeat: 4, length: 4, startingAt: 100)
        let track = try track([note(67, 4, beats: 0.5, grace: true), note(69, 4), note(72, 6)], on: bars)
        let heard = strikes(track, first: 8)
        XCTAssertEqual(heard.map { $0.keys.map(\.midi) }, [[67], [69], [72], [67], [69], [72]])
        assertTimes(heard, [101.925, 102, 103, 103.925, 104, 105])
    }

    func testTheNextStrikeFromAMomentIsTheFirstStillToCome() throws {
        let track = try track([note(60, 0), note(64, 1.5, beats: 0.5), note(67, 4, beats: 2)])
        let next = { (time: TimeInterval) in track.sound(at: track.first(after: time))?.time }
        XCTAssertEqual(next(100.5), 102, "from the count-in, the first One")
        XCTAssertEqual(next(102), 102, "a strike due this instant is still to come")
        XCTAssertEqual(next(102.01), 102.75)
        XCTAssertEqual(next(104.5), 106, "after the last note, the first of the next time through")
    }

    /// A triplet is written on a third of a beat, which no number holds exactly.
    func testAnotherTempoLeavesEveryNoteOnItsBeat() throws {
        let third = 1.0 / 3
        let triplet = [note(60, 0, beats: third), note(62, third, beats: third), note(64, 2 * third, beats: third)]
        let track = try track(triplet + [note(65, 4)])
        let slower = track.on(loop.retimed(to: 60, at: 102.25))
        for index in 4..<16 {
            XCTAssertEqual(slower.beat(of: index), track.beat(of: index))
            XCTAssertEqual(slower.first(fromBeat: track.beat(of: index)), index, "none is left out and none comes twice")
        }
        XCTAssertEqual(slower.beat(at: 102.25), 0.5, accuracy: 1e-9, "half a beat in, as it was")
        XCTAssertEqual(slower.first(after: 102.25), 6, "the third note of the triplet is the next to come")
        let heard = (6..<8).compactMap(slower.sound(at:))
        assertTimes(heard, [102.25 + (2 * third - 0.5), 102.25 + 3.5])
        XCTAssertEqual(heard[0].keys[0].seconds, third * 0.75, accuracy: 1e-9, "a beat is now a second")
    }
}
