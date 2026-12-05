import Combine
import XCTest
@testable import MIDITrainer

/// Another tempo while a section plays: the click and the music go on from the beat they are on. The section
/// is three bars of four at 60, a chord on each One, to a click that makes no sound, on a clock the test moves.
@MainActor
final class LessonTempoChangeTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-11-29")
    private let keys = PassthroughSubject<TimedNote, Never>()
    private let lessonKeys = PassthroughSubject<LessonKey, Never>()
    private let click = SilentClick()
    private var now = 100.0
    private var model: LessonPageModel!

    private var section: LessonSection { lesson.section("score-1")! }
    private var partials: [PartialPass] { model.book.results.compactMap(\.partial) }

    override func setUp() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "tempo_\(UUID().uuidString).sqlite"))
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonTempoChangeTests-\(UUID().uuidString)")!)
        model = LessonFixtures.page(
            lesson, history: history, settings: settings, keys: lessonKeys.eraseToAnyPublisher(),
            notes: keys.eraseToAnyPublisher(), click: click, clock: { self.now }
        )
        model.arrive()
        model.book.set(tempo: 60, clickOn: true, for: section)
    }

    override func tearDown() async throws {
        model.leave()
    }

    /// Strikes the chord on the One of `bar`, counted from the first bar of the time through he is on.
    private func strikeChord(ofBar bar: Int, green count: Int) async {
        guard let loop = model.player.loop else { return XCTFail("nothing plays") }
        let notes = section.notes.filter { $0.isTarget && $0.bar == bar }
        for note in notes {
            keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: loop.time(ofLoopBeat: note.beat) + 0.01))
        }
        await waitFor { self.model.player.green.count == count }
    }

    func testTheTempoKeyLeavesTheClickAndTheMusicOnTheBeatTheyAreOn() async throws {
        model.play(section)
        let loop = try XCTUnwrap(model.player.loop)
        await strikeChord(ofBar: 1, green: 3)
        now = loop.time(ofLoopBeat: 5.5)
        model.player.tick()
        lessonKeys.send(.slower)

        XCTAssertEqual(model.book.tempo(of: section), 58)
        XCTAssertEqual(model.player.run?.tempo, 58)
        XCTAssertEqual(click.loops.count, 1, "the click is not started again")
        XCTAssertEqual(click.stops, 0)
        let slower = try XCTUnwrap(model.player.loop)
        XCTAssertEqual(click.retimed, [slower], "it is given the slower beats to carry on with")
        XCTAssertEqual(slower.tempo, 58)
        XCTAssertEqual(slower.loopBeat(at: now), 5.5, accuracy: 1e-9, "halfway through the second beat of bar 2, as it was")
        XCTAssertEqual(model.player.musicBar?.number, 2)
        XCTAssertEqual(model.player.green.count, 3, "what he had right stays green")
    }

    func testTheTimeThroughHeChangedTheTempoInIsKeptAsOneHeLeftAtTheOldTempo() async throws {
        model.play(section)
        let loop = try XCTUnwrap(model.player.loop)
        await strikeChord(ofBar: 1, green: 3)
        now = loop.time(ofLoopBeat: 5.5)
        model.shiftTempo(by: 2)

        XCTAssertEqual(partials.map(\.leftAtBar), [2])
        XCTAssertEqual(partials.map(\.pass.tempo), [60])
        let faster = try XCTUnwrap(model.player.loop)
        now = faster.time(ofLoopBeat: 12.5)
        model.player.tick()
        XCTAssertEqual(partials.count, 1, "the rest of it, at the new tempo, is kept as nothing more")
        XCTAssertEqual(model.book.passes(of: section), [])
    }

    func testAPassPlayedAfterTheTempoChangedCountsAtTheNewTempo() async throws {
        model.play(section)
        let loop = try XCTUnwrap(model.player.loop)
        now = loop.time(ofLoopBeat: -2)
        model.shiftTempo(by: 2)
        XCTAssertEqual(partials, [], "in the count-in he has left nothing")

        for bar in 1...3 {
            await strikeChord(ofBar: bar, green: bar * 3)
        }
        await waitFor { self.model.book.passes(of: self.section).count == 1 }
        XCTAssertEqual(model.book.passes(of: section).map(\.tempo), [62])
        XCTAssertEqual(model.book.passes(of: section).map(\.clean), [true])
        XCTAssertEqual(model.dots(of: section).done, 1)
    }

    func testAnotherTempoStartsTheStreakAgain() async throws {
        model.selection = BarSelection(sectionId: section.id, from: 1, to: 1)
        model.play(section)
        await strikeChord(ofBar: 1, green: 3)
        await waitFor { self.model.cleanPasses.count == 1 }
        model.shiftTempo(by: -2)
        XCTAssertEqual(model.cleanPasses.count, 0, "clean passes in a row are counted at one tempo")
        XCTAssertNotNil(model.player.run, "and the bars go on repeating")
    }

    func testTheClickByItselfStaysOnTheBeatItIsOnWhenItsTempoChanges() async throws {
        model.toggleMetronomeAlone()
        let before = try XCTUnwrap(model.metronome.playing?.track)
        try await Task.sleep(for: .seconds(0.6))
        let changed = HostClock.now()
        model.shiftTempo(by: 40)
        await waitFor { self.model.metronome.playing?.track.tempo == before.tempo + 40 }
        let after = try XCTUnwrap(model.metronome.playing?.track)
        XCTAssertGreaterThan(before.beat(at: changed), 0.2, "the click had started")
        XCTAssertEqual(after.beat(at: changed), before.beat(at: changed), accuracy: 0.02, "laid again from its start it would be on another beat")
        XCTAssertTrue(model.metronome.isFreeRunning)
    }

    func testWithTheClickOffAnotherTempoStartsNothingAgain() async throws {
        model.book.set(clickOn: false, for: section)
        model.play(section)
        keys.send(TimedNote(note: 64, velocity: 80, time: now))
        await waitFor { self.model.player.green.count == 1 }
        model.shiftTempo(by: 2)
        XCTAssertEqual(model.player.run?.tempo, 62)
        XCTAssertEqual(model.player.green.count, 1, "the time through he is in goes on")
        XCTAssertEqual(partials, [])
    }
}
