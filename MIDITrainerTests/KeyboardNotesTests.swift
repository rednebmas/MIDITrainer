import XCTest
@testable import MIDITrainer

/// Keys the app strikes on the keyboard over MIDI, on the channel and at the volume Sam has set: channel 16
/// and six tenths of full.
@MainActor
final class KeyboardNotesTests: XCTestCase {
    private let midi = MockMIDIService()
    private lazy var notes = KeyboardNotes(midiService: midi, channel: 15, volume: 0.6)

    func testAStruckKeyIsLetGoWhenItsTimeIsUp() async throws {
        notes.strike(60, for: 0.05)
        XCTAssertEqual(midi.sent, ["on 60 76 ch15"])
        try await Task.sleep(for: .seconds(0.25))
        XCTAssertEqual(midi.sent, ["on 60 76 ch15", "off 60 ch15"])
    }

    /// The slip notes of the 11-29 lesson strike a G that is still held from the bar before.
    func testAKeyStruckAgainWhileItSoundsIsLetGoFirstAndThenSoundsItsOwnLength() async throws {
        notes.strike(67, for: 0.1)
        notes.strike(67, for: 0.6)
        XCTAssertEqual(midi.sent, ["on 67 76 ch15", "off 67 ch15", "on 67 76 ch15"])
        try await Task.sleep(for: .seconds(0.3))
        XCTAssertEqual(midi.sent.count, 3, "the first strike's time is up, and the second still sounds")
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertEqual(midi.sent.suffix(1), ["off 67 ch15"])
        XCTAssertEqual(midi.sent.count, 4)
    }

    func testSilenceLetsGoOfEveryKeyThatSoundsAndNoneIsLetGoTwice() async throws {
        notes.play(KeyboardStrike(time: 0, keys: [.init(midi: 48, seconds: 0.1), .init(midi: 64, seconds: 5)]))
        notes.silence()
        XCTAssertEqual(Array(midi.sent.prefix(2)), ["on 48 76 ch15", "on 64 76 ch15"])
        XCTAssertEqual(Set(midi.sent.dropFirst(2)), ["off 48 ch15", "off 64 ch15"])
        try await Task.sleep(for: .seconds(0.3))
        notes.silence()
        XCTAssertEqual(midi.sent.count, 4)
    }

    /// A keyboard that was out of reach when its keys were let go may still be sounding them.
    func testKeysCanBeLetGoWhetherOrNotTheyAreKnownToSound() {
        notes.strike(48, for: 5)
        notes.release([48, 64])
        XCTAssertEqual(midi.sent, ["on 48 76 ch15", "off 48 ch15", "off 64 ch15"])
        notes.silence()
        XCTAssertEqual(midi.sent.count, 3)
    }

    func testAQuieterStrikeIsSentSofterAndNeverSilent() {
        notes.strike(100, level: 0.6, for: 5)
        notes.strike(101, level: 0, for: 5)
        XCTAssertEqual(midi.sent, ["on 100 46 ch15", "on 101 1 ch15"])
    }

    func testTheClickOverMIDIStrikesItsKeyBrieflyAndSilenceLetsItGo() async throws {
        let click = MIDIClickSink(midiService: midi, settings: LessonSettings(), channel: 15, volume: 1)
        click.play(MetronomeClick(time: 0, kind: .one, level: 1))
        click.play(MetronomeClick(time: 0, kind: .offbeat, level: 1))
        XCTAssertEqual(midi.sent, ["on 100 127 ch15", "on 101 76 ch15"])
        try await Task.sleep(for: .seconds(0.25))
        XCTAssertEqual(Set(midi.sent.dropFirst(2)), ["off 100 ch15", "off 101 ch15"])
        click.play(MetronomeClick(time: 0, kind: .beat, level: 1))
        click.silence()
        XCTAssertEqual(Array(midi.sent.suffix(2)), ["on 101 127 ch15", "off 101 ch15"])
    }
}
