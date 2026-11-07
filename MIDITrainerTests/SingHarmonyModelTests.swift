import XCTest
@testable import MIDITrainer

@MainActor
final class SingHarmonyModelTests: SingModelTestCase {
    private func plays(_ note: Int) -> Int { audio.events.filter { $0 == "play \(note)" }.count }

    private func startHarmony(_ options: HarmonyOptions = HarmonyOptions(interval: .only(.perfectFifth), direction: .above)) async throws -> HarmonyStep {
        model.drill = .harmony
        model.harmony = options
        model.start(seed: 5)
        await waitFor { self.model.phase == .sing }
        return try XCTUnwrap(model.prompt?.harmony)
    }

    func testPlaysTheRootAndGradesTheTargetNotTheRoot() async throws {
        let step = try await startHarmony()
        let target = try XCTUnwrap(model.prompt?.target)
        XCTAssertEqual(audio.events, ["begin", "play \(step.root)", "stop"], "the root sounds, then stops on the speaker")
        audio.sing(midi: Double(step.root), seconds: 3)
        XCTAssertEqual(model.phase, .sing, "holding the root is not the target")
        audio.sing(midi: Double(target + 12) + 0.08, seconds: 1.5)
        await waitFor { self.model.lastResult != nil }
        XCTAssertEqual(model.lastResult?.prompt.harmony, step)
        XCTAssertEqual(model.lastResult?.grade?.centerCents ?? 0, 8, accuracy: 0.5, "an octave up still counts")
        XCTAssertEqual(model.intervalStats.map(\.interval), [.perfectFifth])
        model.stop()
    }

    func testReplaySoundsTheRootAgainAndSkipIsRecordedPerInterval() async throws {
        let step = try await startHarmony()
        model.replay()
        audio.sing(midi: Double(model.prompt!.target), seconds: 2)
        XCTAssertNil(model.lastResult, "nothing is graded while the root replays through the speaker")
        await waitFor { self.model.phase == .sing && self.plays(step.root) == 2 }
        model.skip()
        await waitFor { self.model.lastResult != nil }
        XCTAssertEqual(model.lastResult?.outcome, .skipped)
        XCTAssertEqual(model.intervalStats.first?.skipRate, 1)
        XCTAssertNil(model.intervalStats.first?.averageMissCents)
        model.stop()
    }

    func testHeadphonesKeepRestrikingTheRootWhileSinging() async throws {
        audio.outputIsHeadphones = true
        let step = try await startHarmony()
        await waitFor { self.plays(step.root) >= 3 }
        XCTAssertFalse(audio.events.contains("stop"), "the root keeps sounding while he sings")
        model.stop()
        let afterStop = plays(step.root)
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(plays(step.root), afterStop, "restriking stops with the drill")
    }
}
