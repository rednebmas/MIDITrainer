import SQLite3
import XCTest
@testable import MIDITrainer

/// A stored rung is denominated in whatever the clearance setting was when it
/// was written, so the unit must travel with the row. Rows written before the
/// unit was persisted keep a nil unit rather than a fabricated default.
final class MistakeQueueClearanceUnitTests: XCTestCase {
    private var db: Database!
    private var repo: MistakeQueueRepository!
    private let settings = PracticeSettingsSnapshot()

    override func setUp() {
        super.setUp()
        let path = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        db = try! Database(path: path)
        repo = MistakeQueueRepository(db: db)
    }

    private func loaded(_ id: Int64) throws -> QueuedMistake {
        try XCTUnwrap(try repo.loadAll().first { $0.id == id })
    }

    func testInsertRecordsTheClearanceSettingInUse() throws {
        let mistake = try repo.insert(seed: 1, settings: settings, clearance: 8)

        XCTAssertEqual(mistake.clearanceUnit, 8)
        XCTAssertEqual(try loaded(mistake.id).clearanceUnit, 8)
    }

    func testLadderStepRecordsTheUnitThatProducedTheRung() throws {
        let mistake = try repo.insert(seed: 2, settings: settings, clearance: 3)
        XCTAssertEqual(try loaded(mistake.id).clearanceUnit, 3)

        // The setting changed to 8, so the next rung is 3 + 8.
        try repo.update(id: mistake.id, currentClearance: 11, clearanceUnit: 8,
                        totalFailures: 1, questionsWaited: 0)

        let after = try loaded(mistake.id)
        XCTAssertEqual(after.currentClearance, 11)
        XCTAssertEqual(after.clearanceUnit, 8, "the rung must report the unit it was stepped with")
    }

    func testRowsPredatingTheColumnLoadWithNoUnit() throws {
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(settings), encoding: .utf8))
        try db.readWrite { handle in
            try Database.execute(
                statement: """
                INSERT INTO mistake_queue (seed, settingsJson, currentClearance, totalFailures, questionsWaited, queuedAt)
                VALUES (3, '\(json)', 19, 1, 0, 1700000000);
                """,
                db: handle
            )
        }

        let legacy = try XCTUnwrap(try repo.loadAll().first { $0.seed == 3 })
        XCTAssertEqual(legacy.currentClearance, 19)
        XCTAssertNil(legacy.clearanceUnit, "an unknown unit must not be guessed")
    }
}
