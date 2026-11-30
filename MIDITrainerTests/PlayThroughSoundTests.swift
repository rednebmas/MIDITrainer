import XCTest
@testable import MIDITrainer

@MainActor
final class PlayThroughSoundTests: XCTestCase {
    func testTheKeyboardIsHeardThroughThePianoOnlyWithPlayThroughOn() async throws {
        let settings = SettingsStore(defaults: try XCTUnwrap(UserDefaults(suiteName: "play-through-\(UUID().uuidString)")))
        let adapter = CoreMIDIAdapter()
        let playThrough = KeyboardPlayThrough(keyboard: adapter, settings: settings)
        let demo = CaptureDemo(keyboard: adapter)

        let off = await demo.run()
        XCTAssertEqual(off.notesPlayed, 20)
        XCTAssertEqual(off.peakWhilePlaying, 0, "off by default: the keyboard makes no sound here")

        settings.keyboardPlayThrough = true
        let on = await demo.run()
        XCTAssertGreaterThan(on.peakWhilePlaying, 0.01)
        XCTAssertLessThan(on.peakAfterRelease, 0.001, "lifting the keys and the pedal damps every note")
        XCTAssertTrue(playThrough.isEnabled)
    }
}
