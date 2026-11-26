import XCTest
@testable import MIDITrainer

final class TunervalDomainTests: XCTestCase {
    private func outcomes(_ interval: Int, _ pattern: String) -> [TunervalOutcome] {
        pattern.map { TunervalOutcome(interval: interval, isCorrect: $0 == "c") }
    }

    func testDifficultyShrinksByTheOriginalFactorPerNetCorrect() {
        XCTAssertEqual(TunervalDifficulty.cents(netCorrect: 0), 100)
        XCTAssertEqual(TunervalDifficulty.cents(netCorrect: 1), 96.5, accuracy: 1e-9)
        XCTAssertEqual(TunervalDifficulty.cents(netCorrect: 20), 100 * pow(0.965, 20), accuracy: 1e-9)
    }

    func testScoreboardReplaysHistoryWithAFloorAtZeroAndKeepsTheBest() {
        let board = TunervalScoreboard(outcomes: outcomes(4, "ccwwwc") + outcomes(-7, "c"))

        XCTAssertEqual(board[4].netCorrect, 1, "1, 2, 1, 0, 0 (floored), 1")
        XCTAssertEqual(board[4].cents, 96.5, accuracy: 1e-9)
        XCTAssertEqual(board[4].bestCents, 93.1225, accuracy: 1e-9)
        XCTAssertEqual(board[4].answerCount, 6)
        XCTAssertEqual(board[-7].netCorrect, 1)
        XCTAssertEqual(board[2], TunervalIntervalScore(), "an interval never asked starts at 100 cents")
        XCTAssertEqual(board[2].bestCents, 100)
        XCTAssertEqual(board.intervals, [-7, 4])
    }

    func testWeakerIntervalsComeUpFarMoreOften() {
        let board = TunervalScoreboard(outcomes: outcomes(7, String(repeating: "c", count: 65)))
        var rng = SeededGenerator(seed: 42)
        let picks = (0..<1000).map { _ in board.pickInterval(from: [0, 7], using: &rng) }

        XCTAssertGreaterThan(picks.filter { $0 == 0 }.count, 990, "100 cents vs about 10 cents, weighted to the 3.5 power")
        XCTAssertEqual(board.pickInterval(from: [7], using: &rng), 7)
    }

    func testSeededQuestionsAreDeterministic() {
        var first = TunervalQuestionGenerator(seed: 7)
        var second = TunervalQuestionGenerator(seed: 7)
        let settings = TunervalSettings()

        for _ in 0..<20 {
            XCTAssertEqual(first.next(settings: settings, scoreboard: TunervalScoreboard()),
                           second.next(settings: settings, scoreboard: TunervalScoreboard()))
        }
    }

    func testQuestionsFollowTheOriginalRules() {
        var settings = TunervalSettings()
        settings.intervals = [0, 4, -12]
        let board = TunervalScoreboard(outcomes: outcomes(4, "cccc"))
        var generator = TunervalQuestionGenerator(seed: 99)
        let questions = (0..<600).map { _ in generator.next(settings: settings, scoreboard: board) }

        for question in questions {
            XCTAssertTrue(settings.noteRange.contains(question.referenceMidi))
            XCTAssertTrue(settings.intervals.contains(question.interval))
            XCTAssertEqual(question.offsetCents, board[question.interval].cents, accuracy: 1e-9)
            XCTAssertEqual(question.reference.pitch, Double(question.referenceMidi))
            let expected = Double(question.referenceMidi + question.interval) + question.answer.centsSign * question.offsetCents / 100
            XCTAssertEqual(question.question.pitch, expected, accuracy: 1e-9)
            for tone in [question.reference, question.question] {
                XCTAssertTrue((0.5...0.8).contains(tone.seconds), "0.65 ± 0.15 s")
                XCTAssertTrue((0.6...1.0).contains(tone.loudness))
            }
            XCTAssertTrue(question.reference.loudness == 1 || question.question.loudness == 1, "only one note gets quieter")
        }
        for answer in TunervalAnswer.allCases {
            XCTAssertGreaterThan(questions.filter { $0.answer == answer }.count, 150)
        }
    }

    func testNotesNeverGetShorterThanATenthOfASecond() {
        var settings = TunervalSettings()
        settings.noteSeconds = 0.1
        settings.noteVariationSeconds = 2
        var generator = TunervalQuestionGenerator(seed: 3)

        for _ in 0..<200 {
            let question = generator.next(settings: settings, scoreboard: TunervalScoreboard())
            XCTAssertGreaterThanOrEqual(min(question.reference.seconds, question.question.seconds), 0.1)
        }
    }

    func testCompareTonesKeepTheQuestionNotesLengthAndLoudness() {
        var generator = TunervalQuestionGenerator(seed: 5)
        let question = generator.next(settings: TunervalSettings(), scoreboard: TunervalScoreboard())
        let sharp = question.tone(for: .sharp)
        let inTune = question.tone(for: .inTune)

        XCTAssertEqual(sharp.pitch, Double(question.referenceMidi + question.interval) + question.offsetCents / 100, accuracy: 1e-9)
        XCTAssertEqual(inTune.pitch, Double(question.referenceMidi + question.interval))
        XCTAssertEqual(sharp.seconds, question.question.seconds)
        XCTAssertEqual(sharp.loudness, question.question.loudness)
        XCTAssertEqual(question.tone(for: question.answer), question.question)
    }

    func testPitchBendPlaysTheNearestKeyAndBendsTheRest() {
        XCTAssertEqual(PitchBend.split(pitch: 69, rangeSemitones: 2), PitchBend.Split(note: 69, bend: 8192))
        XCTAssertEqual(PitchBend.split(pitch: 69.25, rangeSemitones: 2), PitchBend.Split(note: 69, bend: 9216))
        XCTAssertEqual(PitchBend.split(pitch: 68.6, rangeSemitones: 2), PitchBend.Split(note: 69, bend: 6554))
        XCTAssertEqual(PitchBend.split(pitch: 69.5, rangeSemitones: 1), PitchBend.Split(note: 70, bend: 4096))
        XCTAssertEqual(PitchBend.split(pitch: 60.5, rangeSemitones: 12), PitchBend.Split(note: 61, bend: 7851))
        XCTAssertEqual(PitchBend.split(pitch: 140, rangeSemitones: 2).note, 127)
    }

    func testAverageSeriesStartsEachIntervalAtItsFirstDifficulty() {
        let entries = [entry(0, 50), entry(2, 80), entry(0, 40)]

        XCTAssertEqual(TunervalHistory.series(entries, interval: nil).map(\.cents), [65, 65, 60])
        XCTAssertEqual(TunervalHistory.series(entries, interval: 0).map(\.cents), [50, 40])
        XCTAssertEqual(TunervalHistory.series(entries, interval: 0).map(\.entry.id), [1, 3])
    }

    private var nextID: Int64 = 0

    private func entry(_ interval: Int, _ cents: Double) -> TunervalHistoryEntry {
        nextID += 1
        return TunervalHistoryEntry(
            id: nextID, at: Date(timeIntervalSince1970: Double(nextID)), interval: interval,
            difficultyCents: cents, correctAnswer: .sharp, givenAnswer: .sharp,
            secondsToAnswer: 1, listensAfterMiss: 0
        )
    }
}
