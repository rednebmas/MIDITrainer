import XCTest
@testable import MIDITrainer

final class LearningSchedulerTests: XCTestCase {
    private var db: Database!
    private var repository: LearningProgressRepository!
    private var library = LearningLibrary.empty
    private let settings = PracticeSettingsSnapshot(melodySourceType: .learning)

    override func setUp() {
        super.setUp()
        db = LearningFixture.database()
        repository = LearningProgressRepository(db: db)
    }

    private func makeScheduler(noteCounts: [Int]) -> LearningScheduler {
        library = LearningLibrary(deck: LearningFixture.deck(noteCounts: noteCounts))
        return LearningScheduler(repository: repository, library: { [unowned self] in self.library }, clearance: { 3 })
    }

    /// Asks one question and answers it, returning the excerpt that was asked.
    @discardableResult
    private func ask(_ scheduler: LearningScheduler, passing: Bool) -> LearningExcerpt {
        let seed = scheduler.nextQuestion(currentSettings: settings).seed!
        scheduler.recordCompletion(seed: seed, settings: settings, hadErrors: !passing, mistakeId: nil, sourceName: nil)
        return library.excerpt(for: seed)!
    }

    private func label(_ excerpt: LearningExcerpt) -> String {
        "\(excerpt.entry.phrase.id) \(excerpt.range.lowerBound)..<\(excerpt.range.upperBound)"
    }

    func testPassingWalksEachPhraseFromExcerptsToWholeThenMovesOn() {
        let scheduler = makeScheduler(noteCounts: [14, 7])

        let asked = (0..<9).map { _ in label(ask(scheduler, passing: true)) }

        XCTAssertEqual(asked, [
            "song-1 0..<5", "song-1 5..<10", "song-1 0..<10", "song-1 10..<14", "song-1 0..<14",
            "song-2 0..<4", "song-2 4..<7", "song-2 0..<7",
            "song-1 0..<14"
        ])
    }

    func testAMissedStepComesBackAfterItsGapWhileTheDeckMovesOn() {
        let scheduler = makeScheduler(noteCounts: [14, 14, 14, 14, 14, 14])

        let missed = label(ask(scheduler, passing: false))
        let between = (0..<3).map { _ in label(ask(scheduler, passing: true)) }
        let reasked = label(ask(scheduler, passing: true))
        let after = label(ask(scheduler, passing: true))

        XCTAssertEqual(missed, "song-1 0..<5")
        XCTAssertEqual(between, ["song-2 0..<5", "song-2 5..<10", "song-2 0..<10"])
        XCTAssertEqual(reasked, "song-1 0..<5", "due after three other questions, and still the same excerpt")
        XCTAssertEqual(after, "song-1 5..<10", "once passed, the earlier phrase takes the next new turn")
    }

    func testMissingEverythingStillIntroducesAnUnseenPhraseAtLeastEveryOtherQuestion() {
        let scheduler = makeScheduler(noteCounts: Array(repeating: 4, count: 30))
        var seen: Set<String> = []
        var lastWasUnseen = true

        for question in 0..<40 {
            let phrase = ask(scheduler, passing: false).entry.phrase.id
            let isUnseen = seen.insert(phrase).inserted
            XCTAssertTrue(isUnseen || lastWasUnseen, "question \(question) repeats right after a repeat")
            lastWasUnseen = isUnseen
        }

        XCTAssertGreaterThanOrEqual(seen.count, 20)
    }

    func testABacklogOfDueReviewsCannotStarveUnseenPhrases() throws {
        let scheduler = makeScheduler(noteCounts: Array(repeating: 4, count: 15))
        for index in 1...10 {
            try repository.recordAnswer(LearningProgress(phraseId: "song-\(index)", chainEnd: 4, chunkEnd: 4, gap: 3))
        }
        for _ in 0..<20 { try MistakeQueueRepository(db: db).incrementAllCounters() }
        scheduler.reload()
        XCTAssertEqual(scheduler.pendingCount, 10)
        XCTAssertNil(scheduler.questionsUntilNextReask, "every finished phrase is already due")

        let asked = (0..<10).map { _ in ask(scheduler, passing: true).entry.phrase.id }

        let unseen = (11...15).map { "song-\($0)" }
        XCTAssertEqual(asked.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element), unseen)
        XCTAssertEqual(
            asked.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element),
            (1...5).map { "song-\($0)" },
            "the turns in between go to the most overdue review"
        )
    }

    func testWithNothingNewOrDueTheReviewClosestToDueIsAskedAndWidensWhenPassed() throws {
        let scheduler = makeScheduler(noteCounts: [4, 4, 4])
        for _ in 0..<3 { ask(scheduler, passing: true) }
        XCTAssertEqual(scheduler.pendingCount, 3)
        XCTAssertEqual(scheduler.questionsUntilNextReask, 1)

        let reviews = (0..<3).map { _ in label(ask(scheduler, passing: true)) }

        XCTAssertEqual(reviews, ["song-1 0..<4", "song-2 0..<4", "song-3 0..<4"])
        XCTAssertEqual(try repository.loadAll().map(\.gap), [6, 6, 6])
    }

    func testProgressSurvivesARestartAndFollowsTheDeck() throws {
        let scheduler = makeScheduler(noteCounts: [14, 7])
        ask(scheduler, passing: true)
        ask(scheduler, passing: true)

        let restarted = LearningScheduler(repository: repository, library: { [unowned self] in self.library }, clearance: { 3 })
        XCTAssertEqual(label(ask(restarted, passing: true)), "song-1 0..<10")

        library = LearningLibrary(deck: LearningFixture.deck(song: "other", noteCounts: [5]))
        XCTAssertEqual(label(ask(restarted, passing: true)), "other-1 0..<5", "a phrase that left the deck is never asked")
    }

    func testAnEmptyDeckAsksForAnyMelodyAndRecordsNothing() throws {
        let scheduler = makeScheduler(noteCounts: [])

        XCTAssertEqual(scheduler.nextQuestion(currentSettings: settings), .fresh(seed: nil))
        scheduler.recordCompletion(seed: 12345, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)

        XCTAssertEqual(try repository.loadAll(), [])
        XCTAssertEqual(scheduler.pendingCount, 0)
    }

    func testClearingStartsTheDeckOver() throws {
        let scheduler = makeScheduler(noteCounts: [14])
        ask(scheduler, passing: true)

        scheduler.clearQueue()

        XCTAssertEqual(try repository.loadAll(), [])
        XCTAssertEqual(label(ask(scheduler, passing: true)), "song-1 0..<5")
    }

    func testTwoRowsForOnePhraseReadAsTheOneFurthestAlong() throws {
        try db.readWrite { handle in
            try Database.execute(statement: """
            INSERT INTO learning_progress (phraseId, chainEnd, chunkEnd, gap, waitingSince) VALUES ('song-1', 5, 5, 0, 0);
            INSERT INTO learning_progress (phraseId, chainEnd, chunkEnd, gap, waitingSince) VALUES ('song-1', 10, 10, 0, 0);
            """, db: handle)
        }
        let scheduler = makeScheduler(noteCounts: [14])

        XCTAssertEqual(label(ask(scheduler, passing: true)), "song-1 10..<14")
        XCTAssertEqual(try repository.loadAll().map(\.chunkEnd), [14])
        let rows = try db.readWrite { try SQLStatement("SELECT chainEnd, chunkEnd FROM learning_progress;", $0).rows() }
        XCTAssertEqual(rows, [[.integer(10), .integer(14)], [.integer(10), .integer(14)]])
    }
}
