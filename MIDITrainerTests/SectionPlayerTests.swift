import Combine
import XCTest
@testable import MIDITrainer

@MainActor
final class SectionPlayerTests: XCTestCase {
    private final class Click: SectionClick {
        let lead = 0.5
        var loops: [LessonLoop] = []
        var stops = 0
        func play(_ loop: LessonLoop) { loops.append(loop) }
        func stop() { stops += 1 }
    }

    private let keys = PassthroughSubject<TimedNote, Never>()
    private let click = Click()
    private var now = 100.0
    private var player: SectionPlayer!
    private var finished: [SectionPlayer.Finished] = []
    private var subscription: AnyCancellable?
    private let section = LessonFixtures.bundle("2026-11-29").section("score-1")!

    override func setUp() async throws {
        player = SectionPlayer(notes: keys.eraseToAnyPublisher(), metronome: click, verifier: { _ in WrittenNotesVerifier() }, clock: { self.now })
        subscription = player.finished.sink { self.finished.append($0) }
    }

    /// Plays every note of the section in time for one pass, at tempo 60 where a beat is a second.
    private func playPass(_ pass: Int, firstOne: Double) async {
        for note in section.notes where note.isTarget {
            keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: firstOne + Double(pass) * section.beats + note.beat))
        }
        await waitFor { self.player.green.count == self.section.notes.count { $0.isTarget } }
    }

    func testPlayCountsInOneBarThenLoopsTheSection() throws {
        player.start(section, tempo: 60, clickOn: true, selection: nil)
        let loop = try XCTUnwrap(click.loops.first)
        XCTAssertEqual(loop.start, 100.5)
        XCTAssertEqual(loop.firstOne, 104.5)
        XCTAssertEqual(loop.length, 12)
        XCTAssertEqual(player.run?.pass, 1)
        XCTAssertEqual(player.musicPage, 1)
    }

    func testACleanPassIsReportedTheMomentItsLastNotesAreDown() async {
        player.start(section, tempo: 60, clickOn: true, selection: nil)
        await playPass(0, firstOne: 104.5)
        XCTAssertEqual(finished.map(\.pass.verdict.share), [1])
        now = 116.7
        player.tick()
        XCTAssertEqual(finished.count, 1, "counted once")
        XCTAssertEqual(player.run?.pass, 2)
        XCTAssertEqual(player.green, [])
    }

    func testStoppingSilencesTheClickAndClearsTheNotes() async {
        player.start(section, tempo: 60, clickOn: true, selection: nil)
        let first = section.notes.first { $0.isTarget }!
        keys.send(TimedNote(note: UInt8(first.midi), velocity: 80, time: 104.5 + first.beat))
        await waitFor { !self.player.green.isEmpty }
        now = 106
        player.stop()
        XCTAssertNil(player.run)
        XCTAssertEqual(player.green, [])
        XCTAssertEqual(click.stops, 1)
        XCTAssertEqual(finished.map(\.pass.leftAtBar), [1], "the pass was not finished: he left it in bar 1")
        XCTAssertEqual(finished.first?.run.section.id, section.id)
    }

    func testARunTheAppEndsIsNotOneHeLeft() async {
        player.start(section, tempo: 60, clickOn: true, selection: nil)
        let first = section.notes.first { $0.isTarget }!
        keys.send(TimedNote(note: UInt8(first.midi), velocity: 80, time: 104.5 + first.beat))
        await waitFor { !self.player.green.isEmpty }
        now = 106
        player.stop(leaving: false)
        XCTAssertNil(player.run)
        XCTAssertEqual(finished.count, 0)
    }

    func testStoppingBeforeHeHasComeInReportsNothing() {
        player.start(section, tempo: 60, clickOn: true, selection: nil)
        now = 106
        player.stop()
        XCTAssertEqual(finished.count, 0)
    }

    func testStoppingOnceTheLastNotesAreDownStillCountsThePass() async {
        player.start(section, tempo: 60, clickOn: true, selection: nil)
        await playPass(0, firstOne: 104.5)
        now = 113.5
        player.stop()
        XCTAssertEqual(finished.map(\.pass.verdict.share), [1])
    }

    func testWithTheClickOffThereIsNoClickAndOrderIsEnough() async {
        player.start(section, tempo: 60, clickOn: false, selection: nil)
        XCTAssertTrue(click.loops.isEmpty)
        for note in section.notes where note.isTarget {
            keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: now))
        }
        await waitFor { self.finished.count == 1 }
        XCTAssertEqual(finished.first?.run.clickOn, false)
        XCTAssertEqual(finished.first?.pass.verdict.share, 1)
    }

    func testASectionThatHidesBeatsCoversTheOnesTheClickIsOnOnceHeIsIn() async {
        let chorus = LessonFixtures.bundle("2026-12-01").section("score-3")!
        player.start(chorus, tempo: 60, clickOn: true, selection: nil, covered: 2)
        XCTAssertEqual(player.run?.beatsCovered, 2)
        now = 105
        player.tick()
        XCTAssertEqual(player.covered, [], "the click is running and he has not come in")
        now = 108.6
        keys.send(TimedNote(note: UInt8(chorus.notes[0].midi), velocity: 80, time: 108.5))
        await waitFor { !self.player.covered.isEmpty }
        XCTAssertEqual(player.covered.map(\.beat), [0, 1], "he came in a bar late, on a One")
        now = 111.7
        player.tick()
        XCTAssertEqual(player.covered.map(\.beat), [3, 4])
        player.stop()
        XCTAssertEqual(player.covered, [])
    }

    func testComingBackInOnTheFirstBarOfBarsOnRepeatStartsThemAgainThere() async {
        player.start(section, tempo: 60, clickOn: true, selection: BarSelection(sectionId: section.id, from: 1, to: 2))
        keys.send(TimedNote(note: 64, velocity: 80, time: 104.5))
        await waitFor { self.player.green == ["n3"] }
        now = 116.4
        player.tick()
        XCTAssertEqual(finished.count, 1, "bar 1 and nothing of bar 2, then the loop came round and he sat a bar out")
        now = 116.6
        keys.send(TimedNote(note: 67, velocity: 80, time: 116.5))
        keys.send(TimedNote(note: 64, velocity: 80, time: 116.51))
        await waitFor { self.player.green == ["n3", "n4"] }
        XCTAssertEqual(player.musicBar?.number, 1, "the loop had bar 2 here, and his bar 1 made it the first")
        XCTAssertEqual(player.run?.pass, 2)
    }

    /// Bars 1 and 2 of "Jingle Bells, the verse" (the 12-01 lesson) end on the "and" of 4, half a beat before
    /// the loop comes round at 112.5.
    func testSittingATimeThroughOutAfterBarsThatEndInTheirLastHalfBeatReportsNoPass() async {
        let verse = LessonFixtures.bundle("2026-12-01").section("score-1")!
        let bars = BarSelection(sectionId: verse.id, from: 1, to: 2)
        player.start(verse, tempo: 60, clickOn: true, selection: bars)
        for note in bars.notes(of: verse) where note.isTarget {
            keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: 104.5 + note.beat))
        }
        await waitFor { self.finished.count == 1 }
        XCTAssertEqual(finished.map(\.pass.verdict.share), [1])
        now = 112.7
        player.tick()
        now = 120.7
        player.tick()
        XCTAssertEqual(finished.count, 1, "he sat the second time through out, and its only key is the last note of the first")
    }

    func testBarsOnRepeatLoopOnlyThoseBars() throws {
        let bars = BarSelection(sectionId: section.id, from: 2, to: 3)
        player.start(section, tempo: 60, clickOn: true, selection: bars)
        let loop = try XCTUnwrap(click.loops.first)
        XCTAssertEqual(loop.firstBeat, 4)
        XCTAssertEqual(loop.length, 8)
        XCTAssertEqual(player.run?.selection, bars)
    }
}
