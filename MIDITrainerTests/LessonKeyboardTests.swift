import Combine
import XCTest
@testable import MIDITrainer

/// The keyboard playing a run's notes, on its own queue and the real clock, into a MIDI service that keeps
/// what it is sent. Two beats of count-in, then four beats over and over.
@MainActor
final class LessonKeyboardTests: XCTestCase {
    private let midi = MockMIDIService()
    private var keyboard: LessonKeyboard!

    private var struck: [String] { midi.sent.filter { $0.hasPrefix("on") } }

    override func setUp() async throws {
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonKeyboardTests-\(UUID().uuidString)")!)
        settings.melodyMIDIChannel = 15
        settings.midiOutputVolume = 0.6
        keyboard = LessonKeyboard(midiService: midi, settingsStore: settings)
    }

    override func tearDown() async throws {
        keyboard.stop()
    }

    private func loop(tempo: Double) -> LessonLoop {
        LessonLoop(tempo: tempo, beatsPerBar: 2, length: 4, startingAt: HostClock.now() + 0.1)
    }

    private func note(_ midi: Int, _ beat: Double, beats: Double = 1, grace: Bool = false) -> LessonNote {
        LessonNote(
            id: "\(midi)@\(beat)", midi: midi, bar: 1, beat: beat, beats: beats, grace: grace, tied: false, staff: 0,
            played: true, page: 1, rect: LessonRect(x: 0, y: 0, width: 0, height: 0)
        )
    }

    /// At 120 the first One comes 1.1 s after the start, the second note half a second later.
    func testItPlaysFromTheFirstOneAndStoppingLetsGoOfWhatSounds() async throws {
        keyboard.play([note(48, 0, beats: 4), note(64, 1)], on: loop(tempo: 120))
        try await Task.sleep(for: .seconds(0.8))
        XCTAssertEqual(midi.sent, [], "nothing in the count-in")
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(midi.sent, ["on 48 76 ch15", "on 64 76 ch15"])
        keyboard.stop()
        try await Task.sleep(for: .seconds(0.1))
        XCTAssertEqual(Set(midi.sent.dropFirst(2)), ["off 48 ch15", "off 64 ch15"], "both were sounding")
        try await Task.sleep(for: .seconds(0.7))
        XCTAssertEqual(midi.sent.count, 4, "nothing more is struck, and nothing is let go twice")
    }

    /// The slip notes of the 11-29 lesson open on a grace note. At 120 the first One is 1.1 s after the start.
    func testAGraceNoteIntoTheFirstOneIsAllItPlaysInTheCountIn() async throws {
        keyboard.play([note(62, 0, beats: 0.5, grace: true), note(64, 0, beats: 4)], on: loop(tempo: 120))
        try await Task.sleep(for: .seconds(0.8))
        XCTAssertEqual(midi.sent, [])
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertEqual(midi.sent, ["on 62 76 ch15", "off 62 ch15", "on 64 76 ch15"], "the slip note, let go for the note it leads into")
    }

    /// At 240 a time through is a second, the first One 0.6 s after the start.
    func testItComesRoundWithTheLoopEachNoteLetGoBeforeItIsStruckAgain() async throws {
        keyboard.play([note(60, 0)], on: loop(tempo: 240))
        try await Task.sleep(for: .seconds(2.2))
        keyboard.stop()
        XCTAssertEqual(midi.sent, ["on 60 76 ch15", "off 60 ch15", "on 60 76 ch15", "off 60 ch15"])
    }

    /// Halfway through the second beat at 240, the tempo halves: the third note is 0.3 s away, not 0.15.
    func testAnotherTempoCarriesOnFromTheBeatItIsOnWithNothingStruckTwiceOrLeftOut() async throws {
        let fast = loop(tempo: 240)
        keyboard.play([note(60, 0), note(62, 1), note(64, 2), note(65, 3)], on: fast)
        try await Task.sleep(for: .seconds(max(fast.time(ofLoopBeat: 1.4) - HostClock.now(), 0)))
        let slow = fast.retimed(to: 120, at: HostClock.now())
        keyboard.retime(slow)
        try await Task.sleep(for: .seconds(max(slow.time(ofLoopBeat: 2.5) - HostClock.now(), 0)))
        XCTAssertEqual(struck, ["on 60 76 ch15", "on 62 76 ch15", "on 64 76 ch15"])
        try await Task.sleep(for: .seconds(max(slow.time(ofLoopBeat: 3.5) - HostClock.now(), 0)))
        keyboard.stop()
        XCTAssertEqual(struck, ["on 60 76 ch15", "on 62 76 ch15", "on 64 76 ch15", "on 65 76 ch15"])
    }

    /// He plays the start again and the music goes back to the top: the keyboard lets go and plays from there.
    /// At 240 the first One is 0.6 s after the start, and the new top is where the second note was to come.
    func testPlayingFromTheTopAgainLetsGoOfWhatSoundsAndStartsThere() async throws {
        let first = loop(tempo: 240)
        let notes = [note(48, 0, beats: 4), note(64, 2)]
        keyboard.play(notes, on: first)
        try await Task.sleep(for: .seconds(0.85))
        XCTAssertEqual(midi.sent, ["on 48 76 ch15"])
        keyboard.play(notes, on: first.delayed(byBeats: 2))
        try await Task.sleep(for: .seconds(0.45))
        XCTAssertEqual(midi.sent, ["on 48 76 ch15", "off 48 ch15", "on 48 76 ch15"], "the first note again, not the second")
    }

    func testAKeyboardThatGoesOutOfReachIsLetGoOfAndAgainWhenItIsBack() async throws {
        midi.output.send(MIDIEndpoint(id: 1, name: "Nord", isOffline: false))
        try await Task.sleep(for: .seconds(0.05))
        keyboard.play([note(48, 0, beats: 4), note(64, 3)], on: loop(tempo: 240))
        try await Task.sleep(for: .seconds(0.85))
        XCTAssertEqual(midi.sent, ["on 48 76 ch15"])
        midi.output.send(nil)
        await waitFor { self.midi.sent.count == 3 }
        XCTAssertEqual(Set(midi.sent.dropFirst()), ["off 48 ch15", "off 64 ch15"], "every key of the run, sounding or not")
        midi.output.send(MIDIEndpoint(id: 1, name: "Nord", isOffline: false))
        await waitFor { self.midi.sent.filter { $0.hasPrefix("off") }.count == 4 }
        keyboard.stop()
    }

    func testWithNothingOfHisToStrikeItPlaysNothing() async throws {
        keyboard.play([], on: loop(tempo: 240))
        try await Task.sleep(for: .seconds(0.9))
        XCTAssertEqual(midi.sent, [])
    }
}
