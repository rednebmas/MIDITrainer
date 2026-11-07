import XCTest
@testable import MIDITrainer

@MainActor
final class SingFocusTests: SingModelTestCase {
    private var plays: Int { audio.events.filter { $0.hasPrefix("play") }.count }

    private func startFocused() async throws -> Double {
        model.start(seed: 3)
        await waitFor { self.model.phase == .sing }
        model.toggleFocus()
        XCTAssertTrue(model.isFocused)
        return Double(try XCTUnwrap(model.prompt?.target))
    }

    func testHoldsRepeatWithoutAdvancingOrSaving() async throws {
        let target = try await startFocused()
        audio.sing(midi: target + 0.1, seconds: 1.15)
        XCTAssertEqual(model.live.focusedHolds, 1, "a 1 s hold completes 1.12 s in")
        XCTAssertEqual(model.phase, .sing)
        XCTAssertNil(model.lastResult)
        audio.sing(midi: target + 0.1, seconds: 0.05)
        XCTAssertEqual(model.live.holdProgress, 0, "the hold bar starts over")
        XCTAssertNotNil(model.live.wobbleCents, "the wobble meter stays live across the restart")
        audio.sing(midi: target + 12.1, seconds: 1.5)
        XCTAssertEqual(model.live.focusedHolds, 2, "any octave still counts")
        XCTAssertEqual(plays, 1, "no next note")
        XCTAssertEqual(try repository.dailyProgress(), [])
        model.stop()
        XCTAssertFalse(model.isFocused)
    }

    func testSilenceNeverStopsAFocusedDrill() async throws {
        let target = try await startFocused()
        audio.sing(midi: nil, seconds: 15)
        XCTAssertEqual(model.phase, .sing)
        XCTAssertNil(model.notice)
        XCTAssertFalse(audio.events.contains("end"))
        audio.sing(midi: target, seconds: 1.5)
        XCTAssertEqual(model.live.focusedHolds, 1)
        model.stop()
    }

    func testTurningFocusOffGradesAFreshAttemptAndMovesOn() async throws {
        let target = try await startFocused()
        audio.sing(midi: target, seconds: 1.5)
        audio.sing(midi: target + 0.5, seconds: 2)
        model.toggleFocus()
        XCTAssertFalse(model.isFocused)
        XCTAssertEqual(model.live.focusedHolds, 0)
        audio.sing(midi: target + 0.1, seconds: 1.5)
        await waitFor { self.plays == 2 }
        XCTAssertEqual(model.lastResult?.prompt.target, Int(target), "the same note, now graded")
        XCTAssertEqual(model.lastResult?.secondsToHold ?? 0, 1.12, accuracy: 0.05, "timed from the fresh attempt")
        XCTAssertEqual(try repository.dailyProgress().first?.noteCount, 1, "only the graded attempt is saved")
        model.stop()
    }

    func testReplayStillPausesGradingWhileFocused() async throws {
        let target = try await startFocused()
        model.replay()
        audio.sing(midi: target, seconds: 2)
        XCTAssertEqual(model.live.focusedHolds, 0, "nothing counts while the piano replays through the speaker")
        await waitFor { self.model.phase == .sing && self.plays == 2 }
        audio.sing(midi: target, seconds: 1.5)
        XCTAssertEqual(model.live.focusedHolds, 1)
        model.stop()
    }

    func testFocusWorksInHarmonyAgainstTheTarget() async throws {
        model.drill = .harmony
        let target = try await startFocused()
        let root = Double(try XCTUnwrap(model.prompt?.harmony?.root))
        audio.sing(midi: root, seconds: 3)
        XCTAssertEqual(model.live.focusedHolds, 0, "the root doesn't count")
        audio.sing(midi: target, seconds: 1.5)
        XCTAssertEqual(model.live.focusedHolds, 1)
        model.stop()
    }

    func testFocusOnlyTogglesDuringADrill() {
        model.toggleFocus()
        XCTAssertFalse(model.isFocused)
    }
}
