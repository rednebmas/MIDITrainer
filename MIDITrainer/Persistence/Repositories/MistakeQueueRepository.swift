import Foundation
import SQLite3

/// Repository for persisting and querying the mistake queue.
nonisolated final class MistakeQueueRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    /// Inserts a new mistake into the queue and returns it.
    func insert(seed: UInt64, settings: PracticeSettingsSnapshot, sourceName: String? = nil, clearance: Int = 3, now: Date = Date()) throws -> QueuedMistake {
        try db.readWrite { handle in
            let sql = """
            INSERT INTO mistake_queue (seed, settingsJson, sourceName, currentClearance, clearanceUnit, totalFailures, waitingSince, queuedAt)
            VALUES (?, ?, ?, ?, ?, 1, \(SyncSchema.questionClock), ?);
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare mistake_queue insert")
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_int64(statement, 1, Int64(bitPattern: seed))

            let settingsData = try JSONEncoder().encode(settings)
            let settingsJson = String(data: settingsData, encoding: .utf8) ?? "{}"
            sqlite3_bind_text(statement, 2, settingsJson, -1, SQLITE_TRANSIENT)
            if let sourceName {
                sqlite3_bind_text(statement, 3, sourceName, -1, SQLITE_TRANSIENT)
            } else {
                sqlite3_bind_null(statement, 3)
            }
            sqlite3_bind_int(statement, 4, Int32(clearance))
            sqlite3_bind_int(statement, 5, Int32(clearance))
            sqlite3_bind_double(statement, 6, now.timeIntervalSince1970)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to insert mistake_queue")
            }

            return QueuedMistake(
                id: sqlite3_last_insert_rowid(handle),
                seed: seed,
                settings: settings,
                sourceName: sourceName,
                currentClearance: clearance,
                clearanceUnit: clearance,
                totalFailures: 1,
                questionsWaited: 0,
                queuedAt: now
            )
        }
    }

    /// SQL test for "this mistake_queue row was queued under the melody source bound to
    /// `parameter`", true for every row when that value is NULL. Each melody source has its own
    /// queue, told apart by the source in the settings the mistake was queued with.
    static func inQueue(of parameter: String, row: String = "mistake_queue") -> String {
        "(\(parameter) IS NULL OR json_extract(\(row).settingsJson, '$.melodySourceType') = \(parameter))"
    }

    /// Loads the active (not yet cleared) mistakes of one melody source, or of every source
    /// when `source` is nil, ordered by queuedAt (FIFO).
    func loadAll(source: MelodySourceType? = nil) throws -> [QueuedMistake] {
        try db.readWrite { handle in
            let sql = """
            SELECT id, seed, settingsJson, sourceName, currentClearance, totalFailures,
                   \(SyncSchema.questionClock) - waitingSince, queuedAt, clearanceUnit
            FROM mistake_queue
            WHERE clearedAt IS NULL AND \(Self.inQueue(of: "?1"))
            ORDER BY queuedAt ASC;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare mistake_queue select")
            }
            defer { sqlite3_finalize(statement) }
            if let source {
                sqlite3_bind_text(statement, 1, source.rawValue, -1, SQLITE_TRANSIENT)
            }

            var mistakes: [QueuedMistake] = []
            let decoder = JSONDecoder()

            while sqlite3_step(statement) == SQLITE_ROW {
                guard let jsonPtr = sqlite3_column_text(statement, 2) else { continue }
                guard let jsonData = String(cString: jsonPtr).data(using: .utf8),
                      let settings = try? decoder.decode(PracticeSettingsSnapshot.self, from: jsonData) else { continue }

                let totalFailures: Int? = sqlite3_column_type(statement, 5) == SQLITE_NULL
                    ? nil
                    : Int(sqlite3_column_int(statement, 5))
                let clearanceUnit: Int? = sqlite3_column_type(statement, 8) == SQLITE_NULL
                    ? nil
                    : Int(sqlite3_column_int(statement, 8))
                mistakes.append(QueuedMistake(
                    id: sqlite3_column_int64(statement, 0),
                    seed: UInt64(bitPattern: sqlite3_column_int64(statement, 1)),
                    settings: settings,
                    sourceName: sqlite3_column_text(statement, 3).map { String(cString: $0) },
                    currentClearance: Int(sqlite3_column_int(statement, 4)),
                    clearanceUnit: clearanceUnit,
                    totalFailures: totalFailures,
                    questionsWaited: Int(sqlite3_column_int(statement, 6)),
                    queuedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 7))
                ))
            }

            return mistakes
        }
    }

    /// Updates a mistake's ladder state after a re-ask. `clearanceUnit` is the
    /// clearance setting the new rung is denominated in.
    func update(id: Int64, currentClearance: Int, clearanceUnit: Int, totalFailures: Int?, questionsWaited: Int) throws {
        try db.readWrite { handle in
            let sql = """
            UPDATE mistake_queue
            SET currentClearance = ?, clearanceUnit = ?, totalFailures = ?, waitingSince = \(SyncSchema.questionClock) - ?
            WHERE id = ?;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare mistake_queue update")
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_int(statement, 1, Int32(currentClearance))
            sqlite3_bind_int(statement, 2, Int32(clearanceUnit))
            if let totalFailures {
                sqlite3_bind_int(statement, 3, Int32(totalFailures))
            } else {
                sqlite3_bind_null(statement, 3)
            }
            sqlite3_bind_int(statement, 4, Int32(questionsWaited))
            sqlite3_bind_int64(statement, 5, id)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to update mistake_queue")
            }
        }
    }

    /// Counts one answered question, which ages every queued mistake except `excludedId`.
    func incrementAllCounters(excluding excludedId: Int64? = nil) throws {
        try db.readWrite { handle in
            try Database.execute(statement: SyncSchema.tickQuestionClock, db: handle)
            guard let excludedId else { return }
            let hold = try SQLStatement("UPDATE mistake_queue SET waitingSince = waitingSince + 1 WHERE id = ?1;", handle)
            try hold.run([.integer(excludedId)])
        }
    }

    /// Removes the active entries of one melody source's queue (every source's when `source`
    /// is nil), logging a `removed` clearance event for each so history reconstruction sees
    /// them leave. Rows cleared by the retired mastery mechanic are kept as history.
    func deleteAll(source: MelodySourceType? = nil, now: Date = Date()) throws {
        let active = "clearedAt IS NULL AND \(Self.inQueue(of: "?1"))"
        let scope = source.map { RowValue.text($0.rawValue) } ?? .null
        try db.readWrite { handle in
            try SQLStatement("""
            INSERT INTO mistake_clearance_event (mistakeId, seed, at, kind, clearanceUnit)
            SELECT id, seed, ?2, 'removed', clearanceUnit FROM mistake_queue WHERE \(active);
            """, handle).run([scope, .real(now.timeIntervalSince1970)])
            try SQLStatement("DELETE FROM mistake_queue WHERE \(active);", handle).run([scope])
        }
    }
}
