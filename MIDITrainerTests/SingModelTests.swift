import XCTest
@testable import MIDITrainer

@MainActor
final class SingModelTests: SingModelTestCase {
    func testSpeakerNoteStopsThePianoBeforeGradingThenSavesAndMovesOn() async throws {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        let target = try XCTUnwrap(model.prompt?.target)
        XCTAssertEqual(audio.events, ["begin", "play \(target)", "stop"], "the piano is silent before the mic is graded")

        audio.sing(midi: Double(target) + 12.1, seconds: 3.2)
        await waitFor { audio.events.filter { $0.hasPrefix("play") }.count == 2 }
        XCTAssertEqual(model.lastResult?.prompt.target, target)
        XCTAssertEqual(model.lastResult?.grade?.centerCents ?? 0, 10, accuracy: 0.5)
        XCTAssertEqual(model.lastResult?.secondsToHold ?? 0, 1.12, accuracy: 0.05, "13 frames to smooth, then a 1 s hold")
        XCTAssertEqual(try repository.dailyProgress().first?.noteCount, 1)
        XCTAssertEqual(model.progress.first?.noteCount, 1)
        XCTAssertTrue((45...60).contains(model.prompt?.target ?? 0))

        model.stop()
        XCTAssertEqual(audio.events.last, "end")
        XCTAssertEqual(model.phase, .idle)
        XCTAssertFalse(model.isRunning)
    }

    func testHeadphonesKeepTheReferenceSoundingWhileGrading() async {
        audio.outputIsHeadphones = true
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        XCTAssertEqual(audio.events.count, 2)
        XCTAssertFalse(audio.events.contains("stop"))
        model.stop()
    }

    func testDeniedMicrophoneShowsNoticeWithoutStartingAudio() async {
        audio.permitted = false
        model.start()
        await waitFor { model.notice == .microphoneDenied }
        XCTAssertEqual(audio.events, [])
        XCTAssertFalse(model.isRunning)
    }

    func testSilenceStopsTheDrillInsteadOfRepeatingForever() async {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        audio.sing(midi: nil, seconds: 6.1)
        await waitFor { model.notice == .noVoiceHeard }
        XCTAssertEqual(audio.events.last, "end")
        XCTAssertEqual(try repository.dailyProgress(), [])
    }

    func testFramesOutsideListeningAreIgnored() async {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        model.stop()
        audio.sing(midi: 45, seconds: 1)
        XCTAssertTrue(model.trace.frames.isEmpty)
        XCTAssertEqual(model.live, .none)
    }
}
