import XCTest
@testable import MIDITrainer

/// The metronome on its own queue and the real clock, into a sink that keeps what it is handed.
final class MetronomeTests: XCTestCase {
    private final class Recorder: TrackSink, @unchecked Sendable {
        let lead = 0.05
        private let lock = NSLock()
        private var kept: [MetronomeClick] = []
        private var silenced = 0

        var clicks: [MetronomeClick] { lock.withLock { kept } }
        var silences: Int { lock.withLock { silenced } }

        func play(_ click: MetronomeClick) { lock.withLock { kept.append(click) } }
        func silence() { lock.withLock { silenced += 1 } }
    }

    private let metronome = Metronome()
    private let sink = Recorder()

    private func track(tempo: Int, from start: TimeInterval = 0) -> ClickTrack {
        ClickTrack(freeRunningFrom: start, tempo: tempo, beatsPerBar: 4, settings: MetronomeSettings())
    }

    /// Four clicks a second become two a second about halfway through a beat.
    func testAnotherTempoCarriesOnWithTheNextBeatOfTheBar() async throws {
        let fast = track(tempo: 240, from: HostClock.now() + 0.1)
        metronome.start(fast, through: sink)
        try await Task.sleep(for: .seconds(0.1 + 5.5 * 0.25))
        let slow = track(tempo: 120).keepingPlace(of: fast, at: HostClock.now())
        metronome.start(slow, through: sink, keepingTime: true)
        try await Task.sleep(for: .seconds(2.2))
        XCTAssertEqual(sink.silences, 0, "a click already handed over is not taken back")
        metronome.stop()

        let clicks = sink.clicks
        XCTAssertGreaterThanOrEqual(clicks.count, 9)
        XCTAssertEqual(clicks.map(\.kind), clicks.indices.map { $0 % 4 == 0 ? .one : .beat }, "no beat twice, none left out, the One where it was")
        let gaps = zip(clicks.dropFirst(), clicks).map { $0.time - $1.time }
        XCTAssertTrue(gaps.prefix(4).allSatisfy { abs($0 - 0.25) < 1e-6 }, "\(gaps)")
        XCTAssertTrue(gaps.suffix(3).allSatisfy { abs($0 - 0.5) < 1e-6 }, "\(gaps)")
        XCTAssertTrue(gaps.allSatisfy { $0 > 0.24 && $0 < 0.56 }, "the one gap between is the beat the tempo changed in: \(gaps)")
    }

    /// A long silence is waited out in one step, and must not hold up a click that is turned back on.
    func testBeatsThatClickAgainAreHeardAtTheirNextTurn() async throws {
        var silent = MetronomeSettings()
        silent.patterns[4] = [false, false, false, false]
        let start = HostClock.now() + 0.1
        metronome.start(ClickTrack(freeRunningFrom: start, tempo: 240, beatsPerBar: 4, settings: silent), through: sink)
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertEqual(sink.clicks.count, 0)
        metronome.start(track(tempo: 240, from: start), through: sink, keepingTime: true)
        try await Task.sleep(for: .seconds(0.7))
        metronome.stop()
        XCTAssertGreaterThanOrEqual(sink.clicks.count, 2)
    }

    func testStoppingSilencesTheClick() async throws {
        metronome.start(track(tempo: 240, from: HostClock.now() + 0.1), through: sink)
        try await Task.sleep(for: .seconds(0.3))
        metronome.stop()
        try await Task.sleep(for: .seconds(0.1))
        let heard = sink.clicks.count
        XCTAssertEqual(sink.silences, 1)
        try await Task.sleep(for: .seconds(0.4))
        XCTAssertEqual(sink.clicks.count, heard)
    }
}
