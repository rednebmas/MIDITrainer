import XCTest
@testable import MIDITrainer

/// A phrase starts as short excerpts and grows to the whole phrase as each step is passed.
final class LearningProgressTests: XCTestCase {
    private func steps(noteCount: Int, maxLength: Int) -> [Range<Int>] {
        var progress = LearningProgress(phraseId: "p")
        var asked: [Range<Int>] = []
        while !progress.isLearned(noteCount: noteCount), asked.count < 2 * noteCount {
            let step = progress.step(noteCount: noteCount, maxLength: maxLength)
            asked.append(step)
            progress.record(passed: true, step: step, noteCount: noteCount, unit: 3)
        }
        return asked
    }

    func testFourteenNotePhraseGrowsFromChunksToTheWholePhrase() {
        XCTAssertEqual(steps(noteCount: 14, maxLength: 6), [0..<5, 5..<10, 0..<10, 10..<14, 0..<14])
    }

    func testAPhraseWithinTheLengthSettingIsAskedWholeAtOnce() {
        XCTAssertEqual(steps(noteCount: 6, maxLength: 6), [0..<6])
        XCTAssertEqual(steps(noteCount: 2, maxLength: 6), [0..<2])
    }

    func testChunksAreEvenAndNeverLongerThanTheLengthSetting() {
        XCTAssertEqual(steps(noteCount: 7, maxLength: 6), [0..<4, 4..<7, 0..<7])
        XCTAssertEqual(steps(noteCount: 13, maxLength: 6), [0..<5, 5..<9, 0..<9, 9..<13, 0..<13])
        for noteCount in 1...40 {
            for maxLength in 1...12 {
                let asked = steps(noteCount: noteCount, maxLength: maxLength)
                let chunks = [asked[0]] + asked.filter { $0.lowerBound > 0 }
                XCTAssertTrue(chunks.allSatisfy { $0.count <= maxLength }, "\(noteCount) notes, max \(maxLength)")
                XCTAssertEqual(asked.last, 0..<noteCount)
            }
        }
    }

    func testAMissedStepIsAskedAgainAndWaitsOneClearanceUnit() {
        var progress = LearningProgress(phraseId: "p")
        let first = progress.step(noteCount: 14, maxLength: 6)

        progress.record(passed: false, step: first, noteCount: 14, unit: 3)

        XCTAssertEqual(progress.step(noteCount: 14, maxLength: 6), first)
        XCTAssertEqual(progress.gap, 3)
        XCTAssertTrue(progress.isWaiting)
        XCTAssertFalse(progress.isDue)
    }

    func testAPassedStepMakesTheNextStepNewWithNoWait() {
        var progress = LearningProgress(phraseId: "p", gap: 3, questionsWaited: 3)

        progress.record(passed: true, step: 0..<5, noteCount: 14, unit: 3)

        XCTAssertEqual(progress.gap, 0)
        XCTAssertFalse(progress.isWaiting)
        XCTAssertEqual(progress.step(noteCount: 14, maxLength: 6), 5..<10)
    }

    func testAFinishedPhraseIsReviewedWholeOnTheSameLadderAsOtherQueues() {
        var progress = LearningProgress(phraseId: "p")
        progress.record(passed: true, step: 0..<6, noteCount: 6, unit: 3)
        XCTAssertTrue(progress.isLearned(noteCount: 6))
        XCTAssertEqual(progress.gap, 3)

        progress.record(passed: true, step: 0..<6, noteCount: 6, unit: 3)
        progress.record(passed: true, step: 0..<6, noteCount: 6, unit: 3)
        XCTAssertEqual(progress.gap, 9)

        progress.record(passed: false, step: 0..<6, noteCount: 6, unit: 3)
        XCTAssertEqual(progress.gap, 6)
        XCTAssertEqual(progress.step(noteCount: 6, maxLength: 6), 0..<6)
        XCTAssertTrue(progress.isLearned(noteCount: 6), "a missed review narrows the gap; the phrase stays finished")
    }

    func testChangingTheLengthSettingMidPhraseKeepsWhatWasPassed() {
        var progress = LearningProgress(phraseId: "p")
        progress.record(passed: true, step: 0..<5, noteCount: 14, unit: 3)
        progress.record(passed: true, step: 5..<10, noteCount: 14, unit: 3)

        XCTAssertEqual(progress.step(noteCount: 14, maxLength: 3), 0..<10, "the chunk already passed is joined on, whatever the setting now")
        progress.record(passed: true, step: 0..<10, noteCount: 14, unit: 3)
        XCTAssertEqual(progress.step(noteCount: 14, maxLength: 3), 10..<12)
    }

    func testAPhraseShortenedByANewImportCountsAsFinished() {
        let progress = LearningProgress(phraseId: "p", chainEnd: 10, chunkEnd: 10)
        XCTAssertTrue(progress.isLearned(noteCount: 8))
        XCTAssertEqual(progress.step(noteCount: 8, maxLength: 6), 0..<8)
    }
}
