import XCTest
@testable import MIDITrainer

final class SingDrillTests: XCTestCase {
    private let cMajor = Scale(key: Key(root: .c), type: .major)
    private let range = 45...57

    private func notes(_ drill: SingDrill, seed: UInt64 = 7, count: Int = 40, range: ClosedRange<Int>? = nil) -> [Int] {
        var sequence = SingDrillSequence(drill: drill, range: range ?? self.range, scale: cMajor, rng: SeededGenerator(seed: seed))
        return (0..<count).map { _ in sequence.next() }
    }

    func testSequencesAreReproducibleFromTheSeed() {
        for drill in SingDrill.allCases {
            XCTAssertEqual(notes(drill, seed: 42), notes(drill, seed: 42), "\(drill)")
        }
        XCTAssertNotEqual(notes(.held, seed: 1), notes(.held, seed: 2))
    }

    func testRandomDrillsStayInRangeWithoutRepeatingANote() {
        for drill in [SingDrill.held, .jumps, .fromMemory] {
            let sung = notes(drill)
            XCTAssertTrue(sung.allSatisfy(range.contains), "\(drill)")
            XCTAssertTrue(zip(sung, sung.dropFirst()).allSatisfy { $0 != $1 }, "\(drill)")
        }
    }

    func testJumpsLeapAtLeastAMinorThirdAndAtMostAnOctave() {
        let sung = notes(.jumps)
        XCTAssertTrue(zip(sung, sung.dropFirst()).allSatisfy { (3...12).contains(abs($0 - $1)) })
    }

    func testScalesWalkUpAndBackDownInsideTheRange() {
        XCTAssertEqual(notes(.scale, count: 15), [45, 47, 48, 50, 52, 53, 55, 57, 55, 53, 52, 50, 48, 47, 45])
    }

    func testSingleNoteRangeStillProducesNotes() {
        XCTAssertEqual(notes(.jumps, count: 3, range: 50...50), [50, 50, 50])
        XCTAssertEqual(notes(.scale, count: 2, range: 49...49), [49, 49])
    }

    func testSpeakerPlaybackNeverOverlapsGrading() {
        for drill in SingDrill.allCases {
            XCTAssertTrue(SingTrialPlan(drill: drill, outputIsHeadphones: false).stopsReference, "\(drill)")
        }
        XCTAssertFalse(SingTrialPlan(drill: .held, outputIsHeadphones: true).stopsReference)
        let memory = SingTrialPlan(drill: .fromMemory, outputIsHeadphones: true)
        XCTAssertTrue(memory.stopsReference)
        XCTAssertGreaterThanOrEqual(memory.silenceSeconds, 1)
    }
}
