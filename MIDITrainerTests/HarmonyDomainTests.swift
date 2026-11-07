import XCTest
@testable import MIDITrainer

final class HarmonyDomainTests: XCTestCase {
    private let cMajor = Scale(key: Key(root: .c), type: .major)

    private func prompts(
        _ options: HarmonyOptions, range: ClosedRange<Int> = 45...60, seed: UInt64 = 7, count: Int = 200
    ) -> [SingPrompt] {
        var sequence = SingDrillSequence(drill: .harmony, range: range, scale: cMajor, harmony: options, rng: SeededGenerator(seed: seed))
        return (0..<count).map { _ in sequence.next() }
    }

    func testRootIsDerivedFromTheTargetOnEachSide() {
        let above = HarmonyStep(target: 52, interval: .majorThird, isAbove: true)
        XCTAssertEqual(above.root, 48, "E3 is a major 3rd above C3")
        XCTAssertEqual(above.instruction, "Sing a major 3rd above")
        let below = HarmonyStep(target: 52, interval: .perfectFifth, isAbove: false)
        XCTAssertEqual(below.root, 59, "E3 is a perfect 5th below B3")
        XCTAssertEqual(below.instruction, "Sing a perfect 5th below")
        XCTAssertEqual(SingPrompt(target: 52, harmony: above).reference, 48)
        XCTAssertEqual(SingPrompt(target: 52).reference, 52)
    }

    func testTargetsStayInRangeAndRootsStayOnSampledNotes() {
        for direction in HarmonyDirection.allCases {
            for prompt in prompts(HarmonyOptions(interval: .randomCommon, direction: direction)) {
                let step = try! XCTUnwrap(prompt.harmony)
                XCTAssertTrue((45...60).contains(prompt.target))
                XCTAssertTrue(PianoSamples.notes.contains(step.root))
                XCTAssertEqual(abs(step.root - prompt.target), step.interval.semitones)
                XCTAssertEqual(step.root < prompt.target, step.isAbove)
            }
        }
    }

    func testDirectionChoiceIsRespectedAndBothMixes() {
        let above = prompts(HarmonyOptions(interval: .randomCommon, direction: .above)).compactMap(\.harmony)
        XCTAssertTrue(above.allSatisfy(\.isAbove))
        let below = prompts(HarmonyOptions(interval: .randomCommon, direction: .below)).compactMap(\.harmony)
        XCTAssertTrue(below.allSatisfy { !$0.isAbove })
        let both = prompts(HarmonyOptions(interval: .randomCommon, direction: .both)).compactMap(\.harmony)
        XCTAssertEqual(Set(both.map(\.isAbove)), [true, false])
    }

    func testRandomCommonCoversEveryIntervalAndASingleChoiceDrillsOnlyIt() {
        let random = prompts(HarmonyOptions()).compactMap(\.harmony?.interval)
        XCTAssertEqual(Set(random), Set(HarmonyInterval.allCases))
        let fifths = prompts(HarmonyOptions(interval: .only(.perfectFifth), direction: .both)).compactMap(\.harmony?.interval)
        XCTAssertEqual(Set(fifths), [.perfectFifth])
    }

    func testSequencesAreSeededAndNeverRepeatATarget() {
        XCTAssertEqual(prompts(HarmonyOptions(), seed: 42), prompts(HarmonyOptions(), seed: 42))
        XCTAssertNotEqual(prompts(HarmonyOptions(), seed: 1), prompts(HarmonyOptions(), seed: 2))
        let targets = prompts(HarmonyOptions()).map(\.target)
        XCTAssertTrue(zip(targets, targets.dropFirst()).allSatisfy { $0 != $1 })
    }

    func testRootsThatWouldLeaveThePianoFallBackToTheOtherSide() {
        let lowOctavesAbove = prompts(HarmonyOptions(interval: .only(.octave), direction: .above), range: 40...45)
        for prompt in lowOctavesAbove {
            XCTAssertEqual(prompt.harmony?.isAbove, false, "E2–A2 has no sampled root an octave below")
            XCTAssertEqual(prompt.harmony?.root, prompt.target + 12)
        }
        let highSixthsBelow = prompts(HarmonyOptions(interval: .only(.majorSixth), direction: .below), range: 80...84)
        XCTAssertTrue(highSixthsBelow.allSatisfy { $0.harmony?.isAbove == true && PianoSamples.notes.contains($0.harmony!.root) })
        let edge = prompts(HarmonyOptions(interval: .only(.octave), direction: .above), range: 52...52, count: 3)
        XCTAssertEqual(edge.map(\.harmony?.root), [40, 40, 40], "E3 an octave above E2, the lowest sample")
    }

    func testHeadphonesRestrikeOnlyAHarmonyRoot() {
        XCTAssertEqual(SingTrialPlan(outputIsHeadphones: true, drill: .harmony).restrikeSeconds, 2)
        XCTAssertNil(SingTrialPlan(outputIsHeadphones: true, drill: .random).restrikeSeconds)
        XCTAssertNil(SingTrialPlan(outputIsHeadphones: false, drill: .harmony).restrikeSeconds)
        XCTAssertTrue(SingTrialPlan(outputIsHeadphones: false, drill: .harmony).stopsReference)
    }
}
