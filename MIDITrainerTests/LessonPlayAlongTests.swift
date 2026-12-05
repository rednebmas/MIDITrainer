import Combine
import XCTest
@testable import MIDITrainer

/// The keyboard playing a section's notes for him to hear and play along with. The section is three bars of
/// four at 60, a slip note into two notes on each One, to a click and a keyboard that make no sound, on a
/// clock the test moves.
@MainActor
final class LessonPlayAlongTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-11-29")
    private let keys = PassthroughSubject<TimedNote, Never>()
    private let click = SilentClick()
    private let keyboard = SilentKeyboard()
    private let midi = MockMIDIService()
    private var history: LessonHistoryRepository!
    private var settings: SettingsStore!
    private var now = 100.0
    private var model: LessonPageModel!

    private var section: LessonSection { lesson.section("score-1")! }
    private var partials: [PartialPass] { model.book.results.compactMap(\.partial) }

    override func setUp() async throws {
        history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "along_\(UUID().uuidString).sqlite"))
        settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonPlayAlongTests-\(UUID().uuidString)")!)
        midi.output.send(MIDIEndpoint(id: 1, name: "Nord", isOffline: false))
        model = page()
        model.arrive()
        model.book.set(tempo: 60, clickOn: true, for: section)
        await waitFor { self.model.metronome.outputName != nil }
    }

    override func tearDown() async throws {
        model.leave()
    }

    private func page() -> LessonPageModel {
        LessonFixtures.page(
            lesson, history: history, settings: settings, notes: keys.eraseToAnyPublisher(), click: click,
            keyboard: keyboard, midi: midi, clock: { self.now }
        )
    }

    /// Switches it on and presses play. The grid is the click's.
    private func playAlong(bars: BarSelection? = nil) throws -> LessonLoop {
        model.togglePlayAlong(of: section)
        model.selection = bars
        model.play(section)
        return try XCTUnwrap(click.loops.last)
    }

    /// Strikes every note of a time through where it is written.
    private func strikePass(on loop: LessonLoop) {
        for note in section.notes where note.isTarget {
            keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: loop.time(ofLoopBeat: note.beat)))
        }
    }

    func testItIsOffUntilHeSwitchesItOnAndIsRememberedForThatSectionAlone() {
        XCTAssertFalse(model.book.playAlong(of: section))
        model.togglePlayAlong(of: section)
        XCTAssertTrue(model.book.playAlong(of: section))
        XCTAssertFalse(model.book.playAlong(of: lesson.section("score-2")!))
        model.book.set(tempo: 64, for: section)
        model.leave()
        model = page()
        XCTAssertTrue(model.book.playAlong(of: section), "kept on the device with the section's tempo and click")
        XCTAssertEqual(model.book.tempo(of: section), 64)
        model.togglePlayAlong(of: section)
        XCTAssertFalse(page().book.playAlong(of: section))
    }

    func testWithItOnTheKeyboardPlaysTheNotesOfTheRunOnTheGridOfTheClick() throws {
        let loop = try playAlong()
        XCTAssertEqual(model.player.run?.playAlong, true)
        XCTAssertEqual(keyboard.played.count, 1)
        XCTAssertEqual(keyboard.played.first?.notes, section.notes)
        XCTAssertEqual(keyboard.played.first?.loop, loop)
        now = loop.time(ofLoopBeat: 2)
        model.player.tick()
        XCTAssertEqual(keyboard.played.count, 1, "once, for as long as the music stays on its grid")
    }

    func testItPlaysTheBarsOnRepeat() throws {
        let bars = BarSelection(sectionId: section.id, from: 2, to: 3)
        let loop = try playAlong(bars: bars)
        XCTAssertEqual(keyboard.played.first?.notes, bars.notes(of: section))
        XCTAssertEqual(loop.firstBeat, 4)
        XCTAssertEqual(loop.length, 8)
    }

    func testItPlaysNothingWhileItIsOffOrTheClickIsOffOrThereIsNoKeyboardAndSaysWhy() async {
        XCTAssertNil(model.playAlongCaption(of: section))
        model.play(section)
        XCTAssertEqual(model.player.run?.playAlong, false)
        model.stop()

        model.togglePlayAlong(of: section)
        XCTAssertEqual(model.playAlongCaption(of: section), "Passes with it fill no dot")
        model.toggleClick(of: section)
        XCTAssertEqual(model.playAlongCaption(of: section), "Only with the click on")
        model.play(section)
        XCTAssertEqual(model.player.run?.playAlong, false, "with no click there is no beat to play it on")
        model.stop()
        model.toggleClick(of: section)

        midi.output.send(nil)
        await waitFor { self.model.metronome.outputName == nil }
        XCTAssertEqual(model.playAlongCaption(of: section), "No MIDI keyboard")
        model.play(section)
        XCTAssertEqual(model.player.run?.playAlong, false)
        XCTAssertTrue(keyboard.played.isEmpty)
        XCTAssertEqual(keyboard.stops, 0)
    }

    func testTheMusicGoesOnWithoutHimWhileTheKeyboardPlays() throws {
        let loop = try playAlong()
        now = loop.time(ofLoopBeat: 5.5)
        model.player.tick()
        XCTAssertEqual(model.player.loop, loop, "the keyboard has come in, so the loop does not wait a bar at a time for him")
        XCTAssertEqual(model.player.musicBar?.number, 2)
        now = loop.time(ofLoopBeat: 12.5)
        model.player.tick()
        XCTAssertEqual(model.player.loop, loop, "nor after a time through he sat out")
        XCTAssertEqual(model.player.run?.pass, 2)
        XCTAssertEqual(keyboard.played.count, 1)
        XCTAssertTrue(model.book.results.filter { $0.kind == .pass }.isEmpty, "what the keyboard played is no time through of his")
    }

    /// He sits bar 1 out, then strikes the notes of its One on the One of bar 2, where others are written.
    func testTheStartPlayedAgainTakesTheKeyboardBackToTheTopWithHim() async throws {
        let loop = try playAlong()
        now = loop.time(ofLoopBeat: 4.05)
        for midi in [64, 67] {
            keys.send(TimedNote(note: UInt8(midi), velocity: 80, time: loop.time(ofLoopBeat: 4) + 0.01))
        }
        await waitFor { self.keyboard.played.count == 2 }
        XCTAssertEqual(keyboard.played.last?.loop, loop.delayed(byBars: 1))
        XCTAssertEqual(model.player.loop, loop.delayed(byBars: 1))
        XCTAssertEqual(model.player.musicBar?.number, 1)
    }

    func testAnotherTempoIsFollowedFromTheBeatTheMusicIsOn() throws {
        let loop = try playAlong()
        now = loop.time(ofLoopBeat: 5.5)
        model.player.tick()
        model.shiftTempo(by: -2)
        let slower = try XCTUnwrap(model.player.loop)
        XCTAssertEqual(slower.tempo, 58)
        XCTAssertEqual(keyboard.retimed, [slower])
        XCTAssertEqual(keyboard.played.count, 1, "nothing is started again")
        XCTAssertEqual(keyboard.stops, 0)
        model.player.tick()
        XCTAssertEqual(keyboard.played.count, 1)
    }

    func testStoppingTheBackgroundAndLeavingTheLessonAllStopTheKeyboard() throws {
        _ = try playAlong()
        model.stop()
        XCTAssertEqual(keyboard.stops, 1)
        model.play(section)
        model.pause()
        XCTAssertEqual(keyboard.stops, 2)
        model.arrive()
        model.play(section)
        model.leave()
        XCTAssertEqual(keyboard.stops, 3)
        XCTAssertEqual(keyboard.played.count, 3)
    }

    func testSwitchingItOffWhileItPlaysStartsTheRunAgainWithoutIt() throws {
        _ = try playAlong()
        model.popover = section
        model.togglePlayAlong(of: section)
        XCTAssertEqual(keyboard.stops, 1)
        XCTAssertEqual(model.player.run?.playAlong, false)
        XCTAssertEqual(click.loops.count, 2, "with a count-in of its own")
        XCTAssertEqual(model.popover?.id, section.id, "the panel he switched it in stays open")
        model.togglePlayAlong(of: section)
        XCTAssertEqual(model.player.run?.playAlong, true)
        XCTAssertEqual(keyboard.played.count, 2)
    }

    func testACleanPassWithTheKeyboardPlayingIsKeptForTheCoachAndFillsNoDot() async throws {
        let loop = try playAlong()
        strikePass(on: loop)
        await waitFor { self.partials.count == 1 }
        let kept = try XCTUnwrap(partials.first)
        XCTAssertEqual(kept.pass.playAlong, true)
        XCTAssertTrue(kept.pass.clean)
        XCTAssertNil(kept.bars)
        XCTAssertNil(kept.leftAtBar)
        XCTAssertEqual(model.book.passes(of: section), [], "he did not play it by himself")
        XCTAssertEqual(model.dots(of: section).done, 0)

        now = loop.time(ofLoopBeat: 12.2)
        model.player.tick()
        strikePass(on: loop.delayed(byBeats: 12))
        await waitFor { self.partials.count == 2 }
        XCTAssertNil(model.card, "two clean passes are what the section asks for, and these are not they")
        XCTAssertNotNil(model.player.run, "so it plays on")
    }

    func testAPassHePlaysWithItOffIsKeptAsEverAndSaysNothingOfTheKeyboard() async throws {
        model.play(section)
        strikePass(on: try XCTUnwrap(click.loops.last))
        await waitFor { !self.model.book.passes(of: self.section).isEmpty }
        XCTAssertNil(model.book.passes(of: section).first?.playAlong)
        XCTAssertEqual(model.dots(of: section).done, 1)
        let body = try XCTUnwrap(model.book.results.first { $0.pass != nil }?.body)
        XCTAssertFalse(body.contains("playAlong"), "a build from before reads it exactly as it always has")
    }
}
