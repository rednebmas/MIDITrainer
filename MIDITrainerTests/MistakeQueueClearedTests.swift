import SQLite3
import XCTest
@testable import MIDITrainer

/// Melodies no longer clear by mastery, but rows cleared by the retired
/// mechanic still exist in old databases — they must stay hidden and survive
/// queue resets.
final class MistakeQueueClearedTests: XCTestCase {
    private var db: Database!
    private var repo: MistakeQueueRepository!
    private var stats: StatsRepository!
    private let settings = PracticeSettingsSnapshot()

    override func setUp() {
        super.setUp()
        let path = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        db = try! Database(path: path)
        repo = MistakeQueueRepository(db: db)
        stats = StatsRepository(db: db)
    }

    private func markClearedViaLegacySQL(id: Int64) throws {
        try db.readWrite { handle in
            try Database.execute(
                statement: "UPDATE mistake_queue SET clearedAt = 1700000000 WHERE id = \(id);",
                db: handle
            )
        }
    }

    private func totalRowCount() throws -> Int {
        try db.readWrite { handle in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(handle, "SELECT COUNT(*) FROM mistake_queue;", -1, &statement, nil) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_ROW else {
                throw DatabaseError.statementFailed(message: "count failed")
            }
            return Int(sqlite3_column_int(statement, 0))
        }
    }

    func testLegacyClearedRowsHiddenFromLoadAll() throws {
        let cleared = try repo.insert(seed: 100, settings: settings)
        _ = try repo.insert(seed: 101, settings: settings)
        try markClearedViaLegacySQL(id: cleared.id)

        let active = try repo.loadAll()
        XCTAssertEqual(active.map(\.seed), [101])
    }

    func testDeleteAllPreservesLegacyClearedHistory() throws {
        let cleared = try repo.insert(seed: 100, settings: settings)
        _ = try repo.insert(seed: 101, settings: settings)
        try markClearedViaLegacySQL(id: cleared.id)

        try repo.deleteAll()

        XCTAssertEqual(try repo.loadAll().count, 0)
        XCTAssertEqual(try totalRowCount(), 1, "resetting the queue must not erase legacy mastery history")
    }

    func testQueueStrengthAveragesActiveClearances() throws {
        let first = try repo.insert(seed: 100, settings: settings, clearance: 3)
        try repo.update(id: first.id, currentClearance: 9, clearanceUnit: 3, totalFailures: 1, questionsWaited: 0)
        _ = try repo.insert(seed: 101, settings: settings, clearance: 3)
        let cleared = try repo.insert(seed: 102, settings: settings, clearance: 3)
        try markClearedViaLegacySQL(id: cleared.id)

        let strength = try stats.queueStrength()
        XCTAssertEqual(strength.activeCount, 2)
        XCTAssertEqual(strength.averageClearance ?? 0, 6.0, accuracy: 1e-9, "(9 + 3) / 2")
    }

    func testQueueStrengthOnEmptyTable() throws {
        let strength = try stats.queueStrength()
        XCTAssertEqual(strength, QueueStrength(activeCount: 0, averageClearance: nil))
    }

    func testMigratesFromV8Database() throws {
        let v8Path = NSTemporaryDirectory() + "test_v8_\(UUID().uuidString).sqlite"
        let v8Migrations = Database.defaultMigrations.filter { $0.version <= 8 }
        _ = try Database(path: v8Path, migrations: v8Migrations)

        let migrated = try Database(path: v8Path)
        let migratedRepo = MistakeQueueRepository(db: migrated)
        _ = try migratedRepo.insert(seed: 100, settings: settings)
        XCTAssertEqual(try migratedRepo.loadAll().count, 1)
    }

    func testV10MigrationRenamesColumnsAndBackfillsFailures() throws {
        let v9Path = NSTemporaryDirectory() + "test_v9_\(UUID().uuidString).sqlite"
        let v9Migrations = Database.defaultMigrations.filter { $0.version <= 9 }
        let v9db = try Database(path: v9Path, migrations: v9Migrations)

        let settingsJson = String(data: try JSONEncoder().encode(settings), encoding: .utf8)!
        try v9db.readWrite { handle in
            try Database.execute(statement: """
            INSERT INTO mistake_queue (seed, settingsJson, clearanceDistance, currentClearanceDistance, totalFailures, questionsSinceQueued, queuedAt)
            VALUES (999, '\(settingsJson)', 30, 50, NULL, 2, 1700000000);
            """, db: handle)
        }

        let migrated = try Database(path: v9Path)
        let loaded = try MistakeQueueRepository(db: migrated).loadAll()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].totalFailures, 10, "NULL failures backfilled from legacy minimum: 30 / 3")
        XCTAssertEqual(loaded[0].currentClearance, 50, "raw value carried over — the ladder is unbounded")
        XCTAssertEqual(loaded[0].questionsWaited, 2)
    }

    func testV11MigrationDropsFragmentSpacingColumn() throws {
        let v10Path = NSTemporaryDirectory() + "test_v10_\(UUID().uuidString).sqlite"
        let v10Migrations = Database.defaultMigrations.filter { $0.version <= 10 }
        let v10db = try Database(path: v10Path, migrations: v10Migrations)

        try v10db.readWrite { handle in
            try Database.execute(statement: """
            INSERT INTO fragment_queue (parentMistakeId, fromDegree, fromOctave, toDegree, toOctave,
                intervalSemitones, sourceName, consecutiveCorrect, questionsSinceAsked, totalFailures, queuedAt)
            VALUES (NULL, 5, 4, 1, 5, 5, NULL, 2, 1, 1, 1700000000);
            """, db: handle)
        }

        let migrated = try Database(path: v10Path)
        let loaded = try FragmentQueueRepository(db: migrated).loadAll()
        XCTAssertEqual(loaded.count, 1, "existing fragment rows survive the column drop")
        XCTAssertEqual(try XCTUnwrap(loaded.first).consecutiveCorrect, 2)
    }
}
