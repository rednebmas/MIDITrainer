import XCTest
@testable import MIDITrainer

final class TunervalAnswerRepositoryTests: XCTestCase {
    private var repository: TunervalAnswerRepository!

    override func setUp() {
        super.setUp()
        let db = try! Database(path: NSTemporaryDirectory() + "tunerval_\(UUID().uuidString).sqlite")
        repository = TunervalAnswerRepository(db: db)
    }

    private func record(interval: Int = 4, answer: TunervalAnswer = .sharp, given: TunervalAnswer = .sharp,
                        cents: Double = 50, at date: Date = Date()) -> TunervalAnswerRecord {
        let tone = TunervalTone(pitch: 69, seconds: 0.6, loudness: 1)
        let question = TunervalQuestion(
            interval: interval, referenceMidi: 69, answer: answer, offsetCents: cents,
            reference: tone, question: TunervalTone(pitch: 73.5, seconds: 0.7, loudness: 0.8)
        )
        return TunervalAnswerRecord(question: question, given: given, secondsToAnswer: 2.5, noteRange: 69...81, sound: .midi, at: date)
    }

    func testSavedAnswersReadBackInOrderWithListensAfterAMiss() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        try repository.save(record(interval: 4, cents: 50, at: start))
        let missID = try repository.save(record(interval: -7, answer: .flat, given: .inTune, cents: 80, at: start.addingTimeInterval(5)))
        try repository.setListensAfterMiss(3, forAnswer: missID)

        let entries = try repository.entries()
        XCTAssertEqual(entries.map(\.interval), [4, -7])
        XCTAssertEqual(entries.map(\.isCorrect), [true, false])
        XCTAssertEqual(entries[1].id, missID)
        XCTAssertEqual(entries[1].difficultyCents, 80)
        XCTAssertEqual(entries[1].correctAnswer, .flat)
        XCTAssertEqual(entries[1].givenAnswer, .inTune)
        XCTAssertEqual(entries[1].secondsToAnswer, 2.5)
        XCTAssertEqual(entries.map(\.listensAfterMiss), [0, 3])
        XCTAssertEqual(entries[1].at, start.addingTimeInterval(5))
    }

    func testEntriesCanStartFromADate() throws {
        let boundary = PracticeDay.startOfCurrentPracticeDay()
        try repository.save(record(interval: 2, at: boundary.addingTimeInterval(-60)))
        try repository.save(record(interval: 3, at: boundary.addingTimeInterval(60)))

        XCTAssertEqual(try repository.entries(since: boundary).map(\.interval), [3])
    }

    func testGoalDaysCountPracticeDaysWithEnoughAnswers() throws {
        let today = PracticeDay.startOfCurrentPracticeDay()
        for offset in 0..<3 { try repository.save(record(at: today.addingTimeInterval(Double(offset) * 60))) }
        for offset in 1...2 { try repository.save(record(at: today.addingTimeInterval(-Double(offset) * 60))) }
        try repository.save(record(at: today.addingTimeInterval(-3 * 86_400)))

        XCTAssertEqual(try repository.daysMeetingGoal(2), 2, "today has 3 and the day before 4am has 2")
        XCTAssertEqual(try repository.daysMeetingGoal(3), 1)
        XCTAssertEqual(try repository.daysMeetingGoal(1), 3)
    }
}
