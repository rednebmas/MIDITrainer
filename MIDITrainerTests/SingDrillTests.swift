import XCTest
@testable import MIDITrainer

final class SingDrillTests: XCTestCase {
    private let cMajor = Scale(key: Key(root: .c), type: .major)
    private let range = 45...57

    private func notes(_ drill: SingDrill, seed: UInt64 = 7, count: Int = 40, range: ClosedRange<Int>? = nil) -> [Int] {
        var sequence = SingDrillSequence(drill: drill, range: range ?? self.range, scale: cMajor, rng: SeededGenerator(seed: seed))
        return (0..<count).map { _ in sequence.next().target }
    }

    func testSequencesAreReproducibleFromTheSeed() {
        for drill in SingDrill.allCases {
            XCTAssertEqual(notes(drill, seed: 42), notes(drill, seed: 42), "\(drill)")
        }
        XCTAssertNotEqual(notes(.random, seed: 1), notes(.random, seed: 2))
    }

    func testRandomNotesStayInRangeWithoutRepeatingAndCoverIt() {
        let sung = notes(.random, count: 200)
        XCTAssertTrue(sung.allSatisfy(range.contains))
        XCTAssertTrue(zip(sung, sung.dropFirst()).allSatisfy { $0 != $1 })
        XCTAssertEqual(Set(sung), Set(range))
    }

    func testScalesWalkUpAndBackDownInsideTheRange() {
        XCTAssertEqual(notes(.scale, count: 15), [45, 47, 48, 50, 52, 53, 55, 57, 55, 53, 52, 50, 48, 47, 45])
    }

    func testSingleNoteRangeStillProducesNotes() {
        XCTAssertEqual(notes(.random, count: 3, range: 50...50), [50, 50, 50])
        XCTAssertEqual(notes(.scale, count: 2, range: 49...49), [49, 49])
    }

    func testSpeakerPlaybackNeverOverlapsGrading() {
        let speaker = SingTrialPlan(outputIsHeadphones: false, drill: .random)
        XCTAssertTrue(speaker.stopsReference)
        XCTAssertGreaterThan(speaker.silenceSeconds, 0)
        XCTAssertFalse(SingTrialPlan(outputIsHeadphones: true, drill: .random).stopsReference)
    }
}
