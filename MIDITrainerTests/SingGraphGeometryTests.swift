import XCTest
@testable import MIDITrainer

final class SingGraphGeometryTests: XCTestCase {
    private func harmony(_ interval: HarmonyInterval, above: Bool) -> SingPrompt {
        SingPrompt(target: 55, harmony: HarmonyStep(target: 55, interval: interval, isAbove: above))
    }

    func testRootSitsAtItsTrueDistanceWithTheScaleFittingBoth() {
        let fifthAbove = SingGraphGeometry(prompt: harmony(.perfectFifth, above: true))
        XCTAssertEqual(fifthAbove.rootCents, -700, "the root is a 5th under the target")
        XCTAssertEqual(fifthAbove.lowCents, -775)
        XCTAssertEqual(fifthAbove.highCents, 150)
        XCTAssertGreaterThan(fifthAbove.fraction(cents: -700), fifthAbove.fraction(cents: 0))

        let thirdBelow = SingGraphGeometry(prompt: harmony(.minorThird, above: false))
        XCTAssertEqual(thirdBelow.rootCents, 300, "the root is a 3rd over the target")
        XCTAssertEqual(thirdBelow.lowCents, -150)
        XCTAssertEqual(thirdBelow.highCents, 375)

        let octave = SingGraphGeometry(prompt: harmony(.octave, above: true))
        XCTAssertEqual(octave.rootCents, -1200, "not wrapped onto the target")

        let plain = SingGraphGeometry(prompt: SingPrompt(target: 55))
        XCTAssertNil(plain.rootCents)
        XCTAssertEqual(plain.fraction(cents: 0), 0.5)
    }

    func testNeighborSemitonesFitTheGraphAndSkipTheTarget() {
        XCTAssertEqual(SingGraphGeometry(prompt: SingPrompt(target: 55)).neighborSemitones, [-1, 1])
        XCTAssertEqual(SingGraphGeometry(prompt: harmony(.minorThird, above: false)).neighborSemitones, [-1, 1, 2, 3])
    }

    func testOnsetGlitchFramesAreNotDrawnButTheHeldLineIs() {
        let onset = [-3.68, -2.93, -0.70, 0.35, 0.38, 0.42, 0.46, 0.51]
        let frames = onset.enumerated().map { PitchFrame(time: Double($0.offset) * 0.01, midi: 55 + $0.element) }
        let runs = SingGraphGeometry.segments(frames, target: 55)
        XCTAssertEqual(runs.count, 1)
        XCTAssertEqual(runs[0].map { Int($0.cents.rounded()) }, [35, 38, 42, 46, 51])
    }

    func testRunsBreakOnUnvoicedFramesAndSemitoneJumps() {
        let midi: [Double?] = [55, 55.1, 55.2, nil, 55.2, 55.3, 55.4, 56.6, 56.7, 56.8]
        let frames = midi.enumerated().map { PitchFrame(time: Double($0.offset) * 0.01, midi: $0.element) }
        XCTAssertEqual(SingGraphGeometry.segments(frames, target: 55).map(\.count), [3, 3, 3])
    }
}
