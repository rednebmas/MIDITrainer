import XCTest
@testable import MIDITrainer

final class SingingSignalTests: XCTestCase {
    private let sampleRate = 48_000.0

    private func tone(seconds: Double, midi: (Double) -> Double) -> [Float] {
        var phase = 0.0
        return (0..<Int(sampleRate * seconds)).map { index in
            phase += 2 * .pi * PitchMath.hz(fromMidi: midi(Double(index) / sampleRate)) / sampleRate
            return Float(0.3 * sin(phase))
        }
    }

    private func track(_ samples: [Float]) -> [PitchFrame] {
        PitchTracker(sampleRate: sampleRate).append(samples)
    }

    func testPureTonesReadTheirPitchWithinACent() {
        for midi in [42.0, 45.0, 57.0, 61.3, 69.0] {
            let readings = track(tone(seconds: 1) { _ in midi }).compactMap(\.midi)
            XCTAssertGreaterThan(readings.count, 90, "midi \(midi)")
            XCTAssertEqual(PitchMath.median(readings), midi, accuracy: 0.01, "midi \(midi)")
        }
    }

    func testResolutionIsFinerThanTenCentSteps() {
        let readings = [0.0, 3.0, 6.0].map { cents in
            PitchMath.median(track(tone(seconds: 0.5) { _ in 50 + cents / 100 }).compactMap(\.midi))
        }
        XCTAssertEqual((readings[1] - readings[0]) * 100, 3, accuracy: 0.5)
        XCTAssertEqual((readings[2] - readings[1]) * 100, 3, accuracy: 0.5)
    }

    func testFramesStayOnATenMillisecondGridAcrossBuffers() {
        let tracker = PitchTracker(sampleRate: 44_100)
        let samples = [Float](repeating: 0, count: 44_100)
        let frames = stride(from: 0, to: samples.count, by: 1000).flatMap { start in
            tracker.append(Array(samples[start..<min(start + 1000, samples.count)]))
        }
        XCTAssertEqual(frames.count, 96, accuracy: 2)
        XCTAssertTrue(frames.allSatisfy { $0.midi == nil }, "silence is unvoiced")
        XCTAssertEqual(frames[50].time, 0.5, accuracy: 1e-9)
    }

    func testSteadyToneHasNoWobble() {
        let frames = track(tone(seconds: 3) { _ in 50 })
        let widths = WobbleMeter.heldStretches(frames.map(\.midi)).map { WobbleMeter.measure($0).widthCents }
        XCTAssertEqual(widths.count, 1)
        XCTAssertEqual(widths[0], 0, accuracy: 1)
    }

    func testKnownVibratoReadsItsWidthAndRate() {
        let frames = track(tone(seconds: 3) { 50 + 0.3 * sin(2 * .pi * 5.5 * $0) })
        let measurements = WobbleMeter.heldStretches(frames.map(\.midi)).map(WobbleMeter.measure)
        XCTAssertEqual(measurements.count, 1)
        XCTAssertEqual(measurements[0].widthCents, 58.5, accuracy: 1.5, "60c peak-to-peak vibrato")
        XCTAssertEqual(measurements[0].rateHz, 5.5, accuracy: 0.3)
        XCTAssertEqual(WobbleMeter.liveWidth(frames) ?? 0, 58.5, accuracy: 3)
    }

    func testHeldStretchesSplitOnJumpsAndDropShortRuns() {
        let low: [Double?] = Array(repeating: 50, count: 100)
        let high: [Double?] = Array(repeating: 52, count: 100)
        let blip: [Double?] = Array(repeating: 55, count: 50)
        let stretches = WobbleMeter.heldStretches(low + high + [nil] + blip)
        XCTAssertEqual(stretches.map(\.count), [80, 80], "trimmed 0.1 s each end; 0.5 s blip dropped")
    }
}
