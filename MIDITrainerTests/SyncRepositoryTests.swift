import XCTest
@testable import MIDITrainer

final class SyncRepositoryTests: XCTestCase {
    private let settings = PracticeSettingsSnapshot()

    func testRowsMadeBeforeJoiningKeepTheirRowIdAsGlobalId() throws {
        let device = SyncTestDevice()
        try device.answerQuestion()
        XCTAssertEqual(try device.query("SELECT gid = id FROM note_attempt;"), [[.integer(1)]])
    }

    func testRowsMadeAfterJoiningCarryTheDeviceNumber() throws {
        let device = SyncTestDevice()
        try device.sync.enroll(generation: 1, device: 3, replacingLocalHistory: false)
        try device.answerQuestion()
        let expected = 3 * SyncSchema.deviceMultiplier + 1
        XCTAssertEqual(try device.query("SELECT gid FROM note_attempt;"), [[.integer(expected)]])
    }

    func testJoiningStampsEarlierRowsWithTheDeviceNumber() throws {
        let device = SyncTestDevice()
        try device.answerQuestion()
        try device.sync.enroll(generation: 1, device: 3, replacingLocalHistory: false)
        let expected = 3 * SyncSchema.deviceMultiplier + 1
        XCTAssertEqual(try device.query("SELECT gid FROM note_attempt;"), [[.integer(expected)]])
    }

    func testTwoDevicesBringingTheirOwnHistoryNeverCollide() throws {
        let first = SyncTestDevice()
        let second = SyncTestDevice()
        try first.answerQuestion()
        try second.answerQuestion()
        try first.sync.enroll(generation: 1, device: 1, replacingLocalHistory: false)
        try second.sync.enroll(generation: 1, device: 2, replacingLocalHistory: false)

        try first.send(to: second)
        try second.send(to: first)

        XCTAssertEqual(try first.linkedAttemptCount(), 2)
        XCTAssertEqual(try second.linkedAttemptCount(), 2)
    }

    func testNothingIsQueuedBeforeJoining() throws {
        let device = SyncTestDevice()
        try device.answerQuestion()
        _ = try device.mistakes.insert(seed: 7, settings: settings)
        try device.mistakes.incrementAllCounters()
        XCTAssertEqual(try device.count("sync_outbox"), 0)
    }

    func testJoiningAsTheFirstDeviceQueuesItsWholeHistory() throws {
        let device = SyncTestDevice()
        try device.answerQuestion()
        try device.sync.enroll(generation: 1, device: 1, replacingLocalHistory: false)
        XCTAssertEqual(try device.count("sync_outbox"), 5)
        XCTAssertTrue(try device.sync.hasPendingChanges())
    }

    func testJoiningAnAccountReplacesThisDevicesHistory() throws {
        let device = SyncTestDevice()
        try device.answerQuestion()
        try device.sync.enroll(generation: 1, device: 2, replacingLocalHistory: true)
        XCTAssertEqual(try device.count("note_attempt"), 0)
        XCTAssertFalse(try device.sync.hasPendingChanges())
    }

    func testHistoryArrivesWithParentsRelinkedToLocalRows() throws {
        let first = SyncTestDevice()
        let second = SyncTestDevice()
        try second.answerQuestion()
        try second.answerQuestion()
        try first.answerQuestion()
        try first.sync.enroll(generation: 1, device: 1, replacingLocalHistory: false)
        try second.sync.enroll(generation: 1, device: 2, replacingLocalHistory: true)

        try first.send(to: second)

        XCTAssertEqual(try second.count("note_attempt"), 1)
        XCTAssertEqual(try second.linkedAttemptCount(), 1)
        XCTAssertEqual(try second.query("SELECT id, seed FROM melody_sequence;"), [[.integer(3), .integer(-42)]])
    }

    func testRowsWhoseParentIsGoneStayGroupedOnTheOtherDevice() throws {
        let (first, second) = try SyncTestDevice.pair()
        try first.execute("""
        INSERT INTO mistake_clearance_event (mistakeId, seed, at, kind) VALUES (7, 1, 1, 'queued'), (7, 1, 2, 'removed'),
            (8, 1, 3, 'queued'), (NULL, 1, 4, 'queued');
        """)
        let groups = "SELECT COUNT(DISTINCT mistakeId), COUNT(mistakeId), COUNT(*) FROM mistake_clearance_event;"

        try first.send(to: second)
        XCTAssertEqual(try second.query(groups), [[.integer(2), .integer(3), .integer(4)]])

        try second.execute("UPDATE mistake_clearance_event SET at = at + 10;")
        try second.send(to: first)
        XCTAssertEqual(try first.query(groups), [[.integer(2), .integer(3), .integer(4)]])
        XCTAssertEqual(try first.query("SELECT DISTINCT mistakeId FROM mistake_clearance_event WHERE at < 13 ORDER BY 1;"), [[.integer(7)]])
    }

    func testSmallBatchesNeverSendARowBeforeItsParent() throws {
        let (first, second) = try SyncTestDevice.pair()
        for _ in 0..<4 { try first.answerQuestion() }
        try first.send(to: second, limit: 3)
        XCTAssertEqual(try second.linkedAttemptCount(), 4)
        XCTAssertFalse(try first.sync.hasPendingChanges())
    }

    func testAppliedChangesAreNotQueuedForUploadAgain() throws {
        let (first, second) = try SyncTestDevice.pair()
        try first.answerQuestion()
        _ = try first.mistakes.insert(seed: 7, settings: settings)
        try first.send(to: second)
        XCTAssertFalse(try second.sync.hasPendingChanges())
    }

    func testApplyingTheSameBatchTwiceChangesNothing() throws {
        let (first, second) = try SyncTestDevice.pair()
        try first.answerQuestion()
        let outgoing = try XCTUnwrap(first.sync.nextOutgoingBatch())
        try second.sync.apply(outgoing.batch, seq: 1)
        try second.sync.apply(outgoing.batch, seq: 1)
        XCTAssertEqual(try second.count("note_attempt"), 1)
    }

    func testUpdatesAndDeletesTravel() throws {
        let (first, second) = try SyncTestDevice.pair()
        let mistake = try first.mistakes.insert(seed: 7, settings: settings)
        try first.execute("INSERT INTO sing_result (drill, targetMidi, at) VALUES ('single', 60, 1);")
        try first.send(to: second)

        try first.mistakes.update(id: mistake.id, currentClearance: 9, clearanceUnit: 3, totalFailures: 2, questionsWaited: 0)
        try first.execute("DELETE FROM sing_result;")
        try first.send(to: second)

        XCTAssertEqual(try second.mistakes.loadAll().map(\.currentClearance), [9])
        XCTAssertEqual(try second.count("sing_result"), 0)
    }

    func testQuestionsAnsweredElsewhereAgeTheQueueHere() throws {
        let (first, second) = try SyncTestDevice.pair()
        let waiting = try first.mistakes.insert(seed: 7, settings: settings)
        let reasked = try first.mistakes.insert(seed: 8, settings: settings)
        try first.send(to: second)

        try first.mistakes.incrementAllCounters()
        try first.mistakes.incrementAllCounters(excluding: reasked.id)
        try first.mistakes.update(id: reasked.id, currentClearance: 6, clearanceUnit: 3, totalFailures: 1, questionsWaited: 0)
        try first.send(to: second)

        let queue = try second.mistakes.loadAll()
        XCTAssertEqual(queue.first { $0.seed == waiting.seed }?.questionsWaited, 2)
        XCTAssertEqual(queue.first { $0.seed == reasked.seed }?.questionsWaited, 0)
    }

    func testAgeingTheQueueDoesNotQueueEveryMistake() throws {
        let (first, _) = try SyncTestDevice.pair()
        _ = try first.mistakes.insert(seed: 7, settings: settings)
        try first.sync.markPushed(try XCTUnwrap(first.sync.nextOutgoingBatch()), seq: 1)

        try first.mistakes.incrementAllCounters()

        let outgoing = try XCTUnwrap(first.sync.nextOutgoingBatch())
        XCTAssertEqual(outgoing.batch.ticks, 1)
        XCTAssertTrue(outgoing.batch.tables.isEmpty)
    }

    func testAnUnsentLocalChangeBeatsAnIncomingOne() throws {
        let (first, second) = try SyncTestDevice.pair()
        let mistake = try first.mistakes.insert(seed: 7, settings: settings)
        try first.send(to: second)
        let copy = try XCTUnwrap(second.mistakes.loadAll().first)

        try second.mistakes.update(id: copy.id, currentClearance: 12, clearanceUnit: 3, totalFailures: 1, questionsWaited: 0)
        try first.mistakes.update(id: mistake.id, currentClearance: 6, clearanceUnit: 3, totalFailures: 1, questionsWaited: 0)
        try first.send(to: second)
        try second.send(to: first)

        XCTAssertEqual(try second.mistakes.loadAll().map(\.currentClearance), [12])
        XCTAssertEqual(try first.mistakes.loadAll().map(\.currentClearance), [12])
    }

    func testOnlyQuestionsFromOtherDevicesCountAsElsewhere() throws {
        let (first, second) = try SyncTestDevice.pair()
        try first.answerQuestion(at: 2_000)
        try first.answerQuestion(at: 500)
        try second.answerQuestion(at: 2_000)
        try first.send(to: second)

        let since = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(try StatsRepository(db: second.db).questionsFromOtherDevices(since: since), 1)
        XCTAssertEqual(try StatsRepository(db: first.db).questionsFromOtherDevices(since: since), 0)
    }

    func testSettingsAreNotRecordedBeforeJoining() throws {
        let device = SyncTestDevice()
        try device.sync.recordSettings(json: "{}")
        XCTAssertNil(try device.sync.latestSettingsJSON())
    }

    func testNewestRecordedSettingsReachEveryDevice() throws {
        let (first, second) = try SyncTestDevice.pair()
        try first.sync.recordSettings(json: "old", at: Date(timeIntervalSince1970: 10))
        try second.sync.recordSettings(json: "new", at: Date(timeIntervalSince1970: 20))
        try first.send(to: second)
        try second.send(to: first)
        XCTAssertEqual(try first.sync.latestSettingsJSON(), "new")
        XCTAssertEqual(try second.sync.latestSettingsJSON(), "new")
    }

    func testLeavingKeepsHistoryAndStopsQueueing() throws {
        let (first, _) = try SyncTestDevice.pair()
        try first.answerQuestion()
        try first.sync.unenroll()
        try first.answerQuestion()
        XCTAssertEqual(try first.count("note_attempt"), 2)
        XCTAssertEqual(try first.count("sync_outbox"), 0)
        XCTAssertNil(try first.sync.state().generation)
    }

    func testBatchSurvivesTheWireEncoding() throws {
        let batch = SyncBatch(schema: 18, device: 2, ticks: 5, tables: [
            SyncTableChanges(
                name: "mistake_queue",
                columns: ["seed", "queuedAt", "sourceName", "clearedAt"],
                rows: [[.integer(Int64(bitPattern: UInt64.max - 3)), .real(1_700_000_000.25), .text("Anthropology"), .null]],
                deleted: [SyncSchema.deviceMultiplier + 9]
            )
        ])
        XCTAssertEqual(try SyncBatch(encoded: batch.encoded()), batch)
    }
}
