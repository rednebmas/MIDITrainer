import XCTest
@testable import MIDITrainer

final class SpacedMistakeSchedulerTests: XCTestCase {
    private var db: Database!
    private var repo: MistakeQueueRepository!
    private let settings = PracticeSettingsSnapshot()

    override func setUp() {
        super.setUp()
        let path = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        db = try! Database(path: path)
        repo = MistakeQueueRepository(db: db)
    }

    // MARK: - Fresh question failure adds to queue

    func testFreshQuestionFailureAddsToQueue() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        let q1 = scheduler.nextQuestion(currentSettings: settings)
        XCTAssertEqual(q1, .fresh(seed: nil))

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)

        XCTAssertEqual(scheduler.pendingCount, 1)
        let snapshot = scheduler.queueSnapshot
        XCTAssertEqual(snapshot[0].seed, 100)
        XCTAssertEqual(snapshot[0].currentClearance, 3)
        XCTAssertEqual(snapshot[0].questionsWaited, 0)
    }

    // MARK: - Re-ask becomes due after enough fresh questions

    func testReaskBecomesDueAfterClearance() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id

        for seed in UInt64(200)...201 {
            let q = scheduler.nextQuestion(currentSettings: settings)
            XCTAssertEqual(q, .fresh(seed: nil))
            scheduler.recordCompletion(seed: seed, settings: settings, hadErrors: false, mistakeId: nil, sourceName: nil)
        }
        XCTAssertEqual(scheduler.queueSnapshot[0].questionsWaited, 2)

        let q = scheduler.nextQuestion(currentSettings: settings)
        XCTAssertEqual(q, .fresh(seed: nil))
        scheduler.recordCompletion(seed: 202, settings: settings, hadErrors: false, mistakeId: nil, sourceName: nil)

        let next = scheduler.nextQuestion(currentSettings: settings)
        if case .reask(let seed, _, let id) = next {
            XCTAssertEqual(seed, 100)
            XCTAssertEqual(id, mistakeId)
        } else {
            XCTFail("Expected reask, got fresh")
        }
    }

    // MARK: - Passes climb forever, never clear

    func testPassesWidenGapAndNeverClear() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id

        for expectedClearance in [6, 9, 12, 15] {
            let gap = scheduler.queueSnapshot.first { $0.id == mistakeId }!.currentClearance
            advanceFreshQuestions(scheduler: scheduler, count: gap)
            guard case .reask(_, _, let rid) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
            scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: false, mistakeId: rid, sourceName: nil)

            XCTAssertEqual(scheduler.pendingCount, 1, "mistakes never clear from the queue")
            let after = scheduler.queueSnapshot.first { $0.id == mistakeId }!
            XCTAssertEqual(after.currentClearance, expectedClearance, "each pass widens the gap by one clearance unit")
            XCTAssertEqual(after.questionsWaited, 0)
        }
    }

    func testPassWithNonDefaultClearanceWidensByThatUnit() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 5 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        advanceFreshQuestions(scheduler: scheduler, count: 5)
        guard case .reask(_, _, let rid) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: false, mistakeId: rid, sourceName: nil)

        XCTAssertEqual(scheduler.pendingCount, 1)
        XCTAssertEqual(scheduler.queueSnapshot[0].currentClearance, 10)
    }

    // MARK: - Failure steps back by clearance (floor at base)

    func testReaskFailureResetsCurrentClearance() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id

        XCTAssertEqual(scheduler.queueSnapshot[0].currentClearance, 3)

        for expectedFailures in [2, 3, 4] {
            advanceFreshQuestions(scheduler: scheduler, count: 3)
            let reask = scheduler.nextQuestion(currentSettings: settings)
            guard case .reask(_, _, let rid) = reask else { return XCTFail("Expected reask") }
            scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: rid, sourceName: nil)

            let after = scheduler.queueSnapshot.first { $0.id == mistakeId }!
            XCTAssertEqual(after.currentClearance, 3, "current stays at base clearance after failure from base")
            XCTAssertEqual(after.totalFailures, Optional(expectedFailures))
            XCTAssertEqual(after.questionsWaited, 0)
        }
    }

    func testFailureStepsBackByClearanceFromHighGap() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id

        // Three successful passes: current 3 → 6 → 9 → 12
        for expectedAfter in [6, 9, 12] {
            let gap = scheduler.queueSnapshot.first { $0.id == mistakeId }!.currentClearance
            advanceFreshQuestions(scheduler: scheduler, count: gap)
            guard case .reask(_, _, let rid) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
            scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: false, mistakeId: rid, sourceName: nil)
            XCTAssertEqual(scheduler.queueSnapshot.first { $0.id == mistakeId }!.currentClearance, expectedAfter)
        }

        // Now fail from current=12. Step-back: max(3, 12-3) = 9.
        advanceFreshQuestions(scheduler: scheduler, count: 12)
        guard case .reask(_, _, let ridFail) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: ridFail, sourceName: nil)

        let afterFail = scheduler.queueSnapshot.first { $0.id == mistakeId }!
        XCTAssertEqual(afterFail.currentClearance, 9,
                       "Failure should step current back by one clearance unit (12 − 3 = 9), not reset to base")
        XCTAssertEqual(afterFail.totalFailures, Optional(2), "totalFailures still increments on failure")
    }

    func testFailureAtBaseStaysAtBase() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id
        XCTAssertEqual(scheduler.queueSnapshot[0].currentClearance, 3)

        advanceFreshQuestions(scheduler: scheduler, count: 3)
        guard case .reask(_, _, let rid) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: rid, sourceName: nil)

        let after = scheduler.queueSnapshot.first { $0.id == mistakeId }!
        XCTAssertEqual(after.currentClearance, 3, "max(3, 3-3) = 3 — stays at base floor")
        XCTAssertEqual(after.totalFailures, Optional(2), "totalFailures still bumps")
    }

    func testFailureAfterSuccessStepsBack() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id

        // Pass re-ask: current bumps from 3 to 6
        advanceFreshQuestions(scheduler: scheduler, count: 3)
        guard case .reask(_, _, let rid1) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: false, mistakeId: rid1, sourceName: nil)
        XCTAssertEqual(scheduler.queueSnapshot.first { $0.id == mistakeId }!.currentClearance, 6)

        // Fail next re-ask: current steps back to 3
        advanceFreshQuestions(scheduler: scheduler, count: 6)
        guard case .reask(_, _, let rid2) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: rid2, sourceName: nil)

        let afterFail = scheduler.queueSnapshot.first { $0.id == mistakeId }!
        XCTAssertEqual(afterFail.currentClearance, 3, "current steps back to base on failure")
        XCTAssertEqual(afterFail.totalFailures, Optional(2))
    }

    func testFailureCountDoesNotDependOnSpacingMath() {
        var clearance = 3
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { clearance })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id
        XCTAssertEqual(scheduler.queueSnapshot[0].totalFailures, Optional(1))

        advanceFreshQuestions(scheduler: scheduler, count: 3)
        guard case .reask(_, _, let rid1) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected reask")
        }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: rid1, sourceName: nil)

        clearance = 5

        advanceFreshQuestions(scheduler: scheduler, count: 3)
        guard case .reask(_, _, let rid2) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected reask")
        }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: rid2, sourceName: nil)

        advanceFreshQuestions(scheduler: scheduler, count: 5)
        guard case .reask(_, _, let rid3) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected reask")
        }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: rid3, sourceName: nil)

        let updated = scheduler.queueSnapshot.first { $0.id == mistakeId }!
        XCTAssertEqual(updated.currentClearance, 5)
        XCTAssertEqual(updated.totalFailures, Optional(4), "Failure count should track actual failures, not be derived from spacing values")
    }

    // MARK: - Load queue preserves stored ladder state

    func testLoadQueuePreservesFailureReset() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id
        advanceFreshQuestions(scheduler: scheduler, count: 3)
        guard case .reask(_, _, let rid) = scheduler.nextQuestion(currentSettings: settings) else { return XCTFail("Expected reask") }
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: rid, sourceName: nil)

        let before = scheduler.queueSnapshot.first { $0.id == mistakeId }!
        XCTAssertEqual(before.currentClearance, 3, "current should be base after failure")

        // Simulate app restart by creating a new scheduler from the same DB
        let reloaded = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })
        let after = reloaded.queueSnapshot.first { $0.id == mistakeId }!

        XCTAssertEqual(after.currentClearance, 3, "failure reset must survive restart")
        XCTAssertEqual(after.totalFailures, Optional(2), "Persisted failure count should survive reload")
    }

    func testLoadQueuePreservesHighClearance() {
        let mistake = try! repo.insert(seed: 999, settings: settings, sourceName: nil, clearance: 3)
        try! repo.update(
            id: mistake.id,
            currentClearance: 50,
            clearanceUnit: 3,
            totalFailures: 10,
            questionsWaited: 0
        )

        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })
        let loaded = scheduler.queueSnapshot.first { $0.id == mistake.id }!

        XCTAssertEqual(loaded.currentClearance, 50, "the ladder is unbounded — stored clearance loads as-is")
    }

    // MARK: - Defer (skip due card)

    func testDeferMistakeResetsCounter() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id

        advanceFreshQuestions(scheduler: scheduler, count: 3)
        XCTAssertTrue(scheduler.queueSnapshot[0].isDue, "Should be due after 3 fresh questions")

        scheduler.deferMistake(id: mistakeId)

        let after = scheduler.queueSnapshot.first { $0.id == mistakeId }!
        XCTAssertEqual(after.questionsWaited, 0, "Defer should reset counter")
        XCTAssertFalse(after.isDue, "Deferred mistake should no longer be due")
    }

    func testDeferPersistsAcrossReload() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })
        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let mistakeId = scheduler.queueSnapshot[0].id

        advanceFreshQuestions(scheduler: scheduler, count: 3)
        scheduler.deferMistake(id: mistakeId)

        let reloaded = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })
        let after = reloaded.queueSnapshot.first { $0.id == mistakeId }!
        XCTAssertEqual(after.questionsWaited, 0, "Defer must persist across reload")
        XCTAssertFalse(after.isDue)
    }

    func testDeferredMistakeIsSkippedInNextQuestion() {
        let scheduler = SpacedMistakeScheduler(repository: repo, clearanceProvider: { 3 })

        scheduler.recordCompletion(seed: 100, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let firstId = scheduler.queueSnapshot[0].id
        scheduler.recordCompletion(seed: 200, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
        let secondId = scheduler.queueSnapshot.last!.id

        // Drive the counters without asserting fresh (id=1 would become due partway through)
        for seed in UInt64(1000)...1002 {
            scheduler.recordCompletion(seed: seed, settings: settings, hadErrors: false, mistakeId: nil, sourceName: nil)
        }
        XCTAssertTrue(scheduler.queueSnapshot.allSatisfy { $0.isDue }, "Both should be due")

        scheduler.deferMistake(id: firstId)

        let next = scheduler.nextQuestion(currentSettings: settings)
        guard case .reask(_, _, let returnedId) = next else {
            return XCTFail("Expected reask for the non-deferred mistake")
        }
        XCTAssertEqual(returnedId, secondId, "Deferred mistake should be skipped in favor of the other due mistake")
    }

    // MARK: - Helpers

    private func advanceFreshQuestions(scheduler: SpacedMistakeScheduler, count: Int) {
        for i in 0..<count {
            let q = scheduler.nextQuestion(currentSettings: settings)
            XCTAssertEqual(q, .fresh(seed: nil), "Question \(i) should be fresh during advance")
            scheduler.recordCompletion(
                seed: UInt64(10000 + Int.random(in: 0...999999)),
                settings: settings,
                hadErrors: false,
                mistakeId: nil,
                sourceName: nil
            )
        }
    }
}

extension NextQuestion: Equatable {
    public static func == (lhs: NextQuestion, rhs: NextQuestion) -> Bool {
        switch (lhs, rhs) {
        case (.fresh, .fresh):
            return true
        case (.reask(let s1, _, let m1), .reask(let s2, _, let m2)):
            return s1 == s2 && m1 == m2
        default:
            return false
        }
    }
}
