import Combine
import XCTest
@testable import MIDITrainer

@MainActor
final class SingKeyboardTests: SingModelTestCase {
    private func startSinging() async throws -> Double {
        model.start(seed: 3)
        await waitFor { self.model.phase == .sing }
        audio.sing(midi: nil, seconds: 0.1)
        return Double(try XCTUnwrap(model.prompt?.target))
    }

    private func press(_ event: KeyboardEvent) async {
        keys.send(event)
        for _ in 0..<5 { await Task.yield() }
    }

    func testHeldKeysSuspendGradingAndTheLineKeepsDrawing() async throws {
        let target = try await startSinging()
        await press(.noteOn(Int(target)))
        XCTAssertTrue(model.live.keysDown)
        audio.sing(midi: target, seconds: 3)
        XCTAssertNil(model.lastResult, "the keys' own pitch is never graded")
        XCTAssertEqual(model.live.holdProgress, 0)
        XCTAssertEqual(model.trace.frames.suffix(300).compactMap(\.midi).count, 300, "the pitch line keeps drawing")
        let keyRuns = SingGraphGeometry.keySegments(model.trace.keys, target: Int(target))
        XCTAssertEqual(keyRuns.count, 1)
        XCTAssertEqual(keyRuns[0].first?.cents, 0, "the key is drawn at its exact pitch")
        await press(.noteOff(Int(target)))
        audio.sing(midi: target, seconds: 1.5)
        await waitFor { self.model.lastResult != nil }
        XCTAssertEqual(model.lastResult?.secondsToHold ?? 0, 4.52, accuracy: 0.06, "0.3 s release tail, then a full hold")
        model.stop()
    }

    func testPressingAKeyResetsAPartialHold() async throws {
        let target = try await startSinging()
        audio.sing(midi: target, seconds: 0.8)
        XCTAssertGreaterThan(model.live.holdProgress, 0.5)
        await press(.noteOn(60))
        audio.sing(midi: target, seconds: 0.05)
        XCTAssertEqual(model.live.holdProgress, 0)
        await press(.noteOff(60))
        audio.sing(midi: target, seconds: 0.9)
        XCTAssertNil(model.lastResult, "the hold restarts after the release tail")
        audio.sing(midi: target, seconds: 0.6)
        await waitFor { self.model.lastResult != nil }
        model.stop()
    }

    func testTheSustainPedalCountsAsKeysHeld() async throws {
        let target = try await startSinging()
        await press(.sustain(isDown: true))
        await press(.noteOn(52))
        await press(.noteOff(52))
        audio.sing(midi: target, seconds: 2)
        XCTAssertTrue(model.live.keysDown)
        XCTAssertNil(model.lastResult)
        await press(.sustain(isDown: false))
        audio.sing(midi: target, seconds: 0.2)
        XCTAssertTrue(model.live.keysDown, "inside the release tail")
        audio.sing(midi: target, seconds: 1.3)
        await waitFor { self.model.lastResult != nil }
        model.stop()
    }

    func testFocusOnlyCountsHoldsWithNoKeysDown() async throws {
        let target = try await startSinging()
        model.toggleFocus()
        await press(.noteOn(Int(target)))
        audio.sing(midi: target, seconds: 4)
        XCTAssertEqual(model.live.focusedHolds, 0)
        await press(.noteOff(Int(target)))
        audio.sing(midi: target, seconds: 1.5)
        XCTAssertEqual(model.live.focusedHolds, 1)
        model.stop()
    }

    func testWithoutAKeyboardNothingIsSuspended() async throws {
        let target = try await startSinging()
        audio.sing(midi: target, seconds: 1.5)
        await waitFor { self.model.lastResult != nil }
        XCTAssertFalse(model.live.keysDown)
        XCTAssertTrue(model.trace.keys.allSatisfy(\.notes.isEmpty))
        XCTAssertEqual(model.lastResult?.secondsToHold ?? 0, 1.22, accuracy: 0.05)
        model.stop()
    }
}
