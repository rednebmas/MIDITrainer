import XCTest
@testable import MIDITrainer

@MainActor
final class TunervalMIDIPlayerTests: XCTestCase {
    private let midi = MockMIDIService()
    private var settingsStore: SettingsStore!
    private var player: MIDIBendTonePlayer!

    override func setUp() async throws {
        settingsStore = SettingsStore(defaults: UserDefaults(suiteName: "TunervalMIDIPlayerTests-\(UUID().uuidString)")!)
        settingsStore.melodyMIDIChannel = 2
        settingsStore.midiOutputVolume = 1
        player = MIDIBendTonePlayer(midiService: midi, settingsStore: settingsStore, sleep: { _ in await Task.yield() })
    }

    func testEachNoteBendsBeforeItsNoteOnAndReleasesAfterItsLength() async {
        player.play(TunervalTone(pitch: 69.25, seconds: 0.6, loudness: 0.5))
        await waitFor { self.midi.sent.count == 3 }

        XCTAssertEqual(midi.sent, ["bend 9216 ch2", "on 69 64 ch2", "off 69 ch2"])
    }

    func testTheBendRangeSettingScalesTheBend() async {
        settingsStore.tunerval.pitchBendRange = 1
        player.play(TunervalTone(pitch: 68.5, seconds: 0.6, loudness: 1))
        await waitFor { self.midi.sent.count == 3 }

        XCTAssertEqual(midi.sent.first, "bend 4096 ch2", "68.5 rounds to 69, half a semitone down at ±1")
    }

    func testSilenceReleasesTheSoundingNoteAndCentersTheBend() {
        player.play(TunervalTone(pitch: 76.4, seconds: 5, loudness: 1))
        player.silence()

        XCTAssertEqual(midi.sent, ["bend 9830 ch2", "on 76 127 ch2", "off 76 ch2", "bend 8192 ch2"])
    }

    func testANewNoteReleasesTheOneStillSounding() {
        player.play(TunervalTone(pitch: 60, seconds: 5, loudness: 1))
        player.play(TunervalTone(pitch: 64, seconds: 5, loudness: 1))

        XCTAssertEqual(midi.sent, ["bend 8192 ch2", "on 60 127 ch2", "off 60 ch2", "bend 8192 ch2", "on 64 127 ch2"])
    }
}
