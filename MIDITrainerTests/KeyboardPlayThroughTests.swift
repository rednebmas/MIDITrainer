import XCTest
@testable import MIDITrainer

@MainActor
final class KeyboardPlayThroughTests: XCTestCase {
    private var struck: [UInt8] = []
    private var damped: [Int] = []
    private var keyboard: KeyboardPlayThrough!

    override func setUp() async throws {
        keyboard = KeyboardPlayThrough(
            strike: { [unowned self] note, _ in
                struck.append(note)
                return .init(index: struck.count, strike: struck.count)
            },
            damp: { [unowned self] in damped.append($0.index) }
        )
        keyboard.isEnabled = true
    }

    func testAKeySoundsUntilItIsLifted() {
        keyboard.play(.noteOn(noteNumber: 60, velocity: 90))
        XCTAssertEqual(struck, [60])
        XCTAssertEqual(damped, [])

        keyboard.play(.noteOff(noteNumber: 60))
        XCTAssertEqual(damped, [1])
    }

    func testTheSustainPedalHoldsLiftedKeysUntilItComesUp() {
        keyboard.pedal(isDown: true)
        keyboard.play(.noteOn(noteNumber: 60, velocity: 90))
        keyboard.play(.noteOn(noteNumber: 64, velocity: 90))
        keyboard.play(.noteOff(noteNumber: 60))
        keyboard.play(.noteOff(noteNumber: 64))
        XCTAssertEqual(damped, [])

        keyboard.pedal(isDown: false)
        XCTAssertEqual(damped, [1, 2])
    }

    func testAKeyStillDownSurvivesThePedalComingUp() {
        keyboard.pedal(isDown: true)
        keyboard.play(.noteOn(noteNumber: 60, velocity: 90))
        keyboard.pedal(isDown: false)
        XCTAssertEqual(damped, [])

        keyboard.play(.noteOff(noteNumber: 60))
        XCTAssertEqual(damped, [1])
    }

    func testStrikingAHeldKeyAgainDampsTheEarlierStrike() {
        keyboard.play(.noteOn(noteNumber: 60, velocity: 90))
        keyboard.play(.noteOn(noteNumber: 60, velocity: 40))
        XCTAssertEqual(struck, [60, 60])
        XCTAssertEqual(damped, [1])
    }

    func testNothingSoundsWhileOffAndTurningItOffSilencesWhatWasSounding() {
        keyboard.pedal(isDown: true)
        keyboard.play(.noteOn(noteNumber: 60, velocity: 90))
        keyboard.play(.noteOn(noteNumber: 64, velocity: 90))
        keyboard.play(.noteOff(noteNumber: 64))

        keyboard.isEnabled = false
        XCTAssertEqual(Set(damped), [1, 2])

        keyboard.play(.noteOn(noteNumber: 67, velocity: 90))
        XCTAssertEqual(struck, [60, 64])
    }

    func testANoteOutsideTheRecordedRangeIsRetunedFromTheNearestRecording() {
        XCTAssertEqual(PianoSampleLibrary.rate(from: 40, to: 40), 1)
        XCTAssertEqual(PianoSampleLibrary.rate(from: 40, to: 28), 0.5, accuracy: 0.0001)
        XCTAssertEqual(PianoSampleLibrary.rate(from: 84, to: 108), 4, accuracy: 0.0001)
        XCTAssertEqual(PianoSampleLibrary.rate(from: 84, to: 91), 1.4983, accuracy: 0.0001)
    }
}

final class BackgroundAudioPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testTheEngineAlwaysRunsInTheForeground() {
        XCTAssertTrue(BackgroundAudioPolicy().engineShouldRun(at: now))
    }

    func testInTheBackgroundTheEngineStaysOffWhenNothingNeedsIt() {
        let policy = BackgroundAudioPolicy(inBackground: true, isNeededInBackground: false, lastPlayedAt: now)
        XCTAssertFalse(policy.engineShouldRun(at: now), "not recording, no play-through: sleep like any other app")
    }

    func testInTheBackgroundTheEngineRunsOnlyWhileTheKeyboardIsInUse() {
        var policy = BackgroundAudioPolicy(quietLimit: 360, inBackground: true, isNeededInBackground: true)
        XCTAssertFalse(policy.engineShouldRun(at: now), "nothing played: let the app sleep")

        policy.lastPlayedAt = now
        XCTAssertTrue(policy.engineShouldRun(at: now.addingTimeInterval(359)))
        XCTAssertFalse(policy.engineShouldRun(at: now.addingTimeInterval(360)))
    }

    func testTheAppStaysAwakeLongEnoughToCloseTheSession() {
        XCTAssertGreaterThan(BackgroundAudioPolicy().quietLimit, CaptureRecorder.Limits().silence)
    }
}

final class CaptureCodingTests: XCTestCase {
    func testAMIDILineIsWrittenInTheDocumentedFormat() throws {
        let record = CaptureRecord.midi(source: "Nord Stage 4", transport: .coreMIDI, host: 1300, bytes: [0x90, 0x3C, 0x64],
                                        at: Date(timeIntervalSince1970: 1_800_000_000.5))
        let line = String(decoding: try CaptureCoding.line(for: record), as: UTF8.self)
        XCTAssertEqual(line, #"{"bytes":"903c64","host":1300,"source":"Nord Stage 4","transport":"coremidi","wall":"2027-01-15T08:00:00.500Z"}"# + "\n")
    }

    func testAMarkerLineRoundTrips() throws {
        let marker = CaptureRecord.marker("bluetoothLinkConnected", info: ["name": "MD-BT01"], host: 7, at: Date(timeIntervalSince1970: 1_800_000_000))
        let line = try CaptureCoding.line(for: marker)
        XCTAssertEqual(String(decoding: line, as: UTF8.self),
                       #"{"host":7,"info":{"name":"MD-BT01"},"marker":"bluetoothLinkConnected","wall":"2027-01-15T08:00:00.000Z"}"# + "\n")
        XCTAssertEqual(CaptureCoding.records(in: line), [marker])
    }
}
