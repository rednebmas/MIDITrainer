import XCTest
@testable import MIDITrainer

@MainActor
final class SingModelControlTests: SingModelTestCase {
    private var plays: Int { audio.events.filter { $0.hasPrefix("play") }.count }

    func testNoteWaitsUntilHeldInsteadOfCuttingOff() async throws {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        let target = Double(try XCTUnwrap(model.prompt?.target))
        audio.sing(midi: target + 0.6, seconds: 5)
        XCTAssertEqual(model.phase, .sing, "5 s off pitch keeps listening")
        XCTAssertEqual(plays, 1)
        audio.sing(midi: target + 0.1, seconds: 1.5)
        await waitFor { plays == 2 }
        XCTAssertEqual(model.lastResult?.secondsToHold ?? 0, 6.12, accuracy: 0.05)
        model.stop()
    }

    func testReplayOnSpeakerPausesGradingWhileThePianoSounds() async throws {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        let target = try XCTUnwrap(model.prompt?.target)
        audio.sing(midi: nil, seconds: 1)
        model.replay()
        audio.sing(midi: Double(target), seconds: 2)
        XCTAssertNil(model.lastResult, "frames heard during the replay are not graded")
        await waitFor { model.phase == .sing && plays == 2 }
        XCTAssertEqual(Array(audio.events.suffix(2)), ["play \(target)", "stop"])
        audio.sing(midi: Double(target), seconds: 1.5)
        await waitFor { plays == 3 }
        XCTAssertEqual(model.lastResult?.prompt.target, target)
        XCTAssertEqual(model.lastResult?.secondsToHold ?? 0, 4.12, accuracy: 0.05, "time to hold counts from the first prompt, through the replay")
        model.stop()
    }

    func testReplayWithHeadphonesJustSoundsTheNoteAgain() async throws {
        audio.outputIsHeadphones = true
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        let target = try XCTUnwrap(model.prompt?.target)
        model.replay()
        XCTAssertEqual(Array(audio.events.suffix(2)), ["play \(target)", "play \(target)"])
        XCTAssertEqual(model.phase, .sing)
        audio.sing(midi: Double(target), seconds: 1.5)
        await waitFor { model.lastResult != nil }
        model.stop()
    }

    func testSkipMovesOnAndIsLeftOutOfProgress() async throws {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        let target = try XCTUnwrap(model.prompt?.target)
        model.skip()
        await waitFor { plays == 2 }
        XCTAssertEqual(model.lastResult, SingModel.LastResult(prompt: SingPrompt(target: target), outcome: .skipped))
        XCTAssertEqual(model.progress, [])
        XCTAssertEqual(try repository.dailyProgress(), [])
        model.stop()
    }

    func testReplayAndSkipDoNothingOutsideListening() async {
        model.replay()
        model.skip()
        XCTAssertEqual(audio.events, [])
        XCTAssertNil(model.lastResult)
    }
}
