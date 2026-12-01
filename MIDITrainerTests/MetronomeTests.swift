import XCTest
@testable import MIDITrainer

final class MetronomeTests: XCTestCase {
    private final class Sink: ClickSink, @unchecked Sendable {
        let lead = 0.1
        private let lock = NSLock()
        private var played: [MetronomeClick] = []
        private var silences = 0

        var clicks: [MetronomeClick] { lock.withLock { played } }
        var silenced: Int { lock.withLock { silences } }
        func play(_ click: MetronomeClick) { lock.withLock { played.append(click) } }
        func silence() { lock.withLock { silences += 1 } }
    }

    /// In three at 300, where a beat is a fifth of a second. The One moves a beat later while the click runs,
    /// between the moments beat 2 and beat 3 of the first bar are handed over.
    func testMovingTheOneLosesNoClickAndSilencesNothing() async throws {
        let (sink, metronome) = (Sink(), Metronome())
        let loop = LessonLoop(tempo: 300, beatsPerBar: 3, length: 3, startingAt: HostClock.now() + 0.2)
        metronome.start(ClickTrack(loop: loop, settings: MetronomeSettings()), through: sink)
        try await Task.sleep(for: .seconds(1))
        metronome.move(to: ClickTrack(loop: loop.delayed(byBeats: 1), settings: MetronomeSettings()))
        try await Task.sleep(for: .seconds(1.4))
        XCTAssertEqual(sink.silenced, 0)
        metronome.stop()
        let beats = sink.clicks.map { Int(loop.loopBeat(at: $0.time).rounded()) }
        XCTAssertEqual(beats, Array(-3..<beats.count - 3), "every beat of the pulse once, the count-in included")
        let ones = zip(beats, sink.clicks).filter { $0.1.kind == .one }.map(\.0)
        XCTAssertEqual(Array(ones.prefix(4)), [-3, 0, 4, 7], "the count-in, the first One, then the One a beat later in every bar")
    }
}
