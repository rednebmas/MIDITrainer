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
            INSERT INTO mistake_queue (seed, settingsJson, sourceName, currentClearance, clearanceUnit, totalFailures, questionsWaited, queuedAt)
            VALUES (?, ?, ?, ?, ?, 1, 0, ?);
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

    /// Loads all active (not yet cleared) mistakes ordered by queuedAt (FIFO).
    func loadAll() throws -> [QueuedMistake] {
        try db.readWrite { handle in
            let sql = """
            SELECT id, seed, settingsJson, sourceName, currentClearance, totalFailures, questionsWaited, queuedAt, clearanceUnit
            FROM mistake_queue
            WHERE clearedAt IS NULL
            ORDER BY queuedAt ASC;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare mistake_queue select")
            }
            defer { sqlite3_finalize(statement) }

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
            SET currentClearance = ?, clearanceUnit = ?, totalFailures = ?, questionsWaited = ?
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

    /// Increments questionsWaited for entries, optionally excluding a specific ID.
    func incrementAllCounters(excluding excludedId: Int64? = nil) throws {
        try db.readWrite { handle in
            if let excludedId {
                let sql = "UPDATE mistake_queue SET questionsWaited = questionsWaited + 1 WHERE id != ?;"
                var statement: OpaquePointer?
                guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                    throw DatabaseError.statementFailed(message: "Failed to prepare mistake_queue increment with exclusion")
                }
                defer { sqlite3_finalize(statement) }

                sqlite3_bind_int64(statement, 1, excludedId)

                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw DatabaseError.statementFailed(message: "Failed to increment mistake_queue with exclusion")
                }
            } else {
                let sql = "UPDATE mistake_queue SET questionsWaited = questionsWaited + 1;"
                try Database.execute(statement: sql, db: handle)
            }
        }
    }

    /// Removes all active entries from the queue, logging a `removed` clearance
    /// event for each so history reconstruction sees them leave. Rows cleared
    /// by the retired mastery mechanic are kept as history.
    func deleteAll(now: Date = Date()) throws {
        try db.readWrite { handle in
            let logSql = """
            INSERT INTO mistake_clearance_event (mistakeId, seed, at, kind, clearanceUnit)
            SELECT id, seed, ?, 'removed', clearanceUnit FROM mistake_queue WHERE clearedAt IS NULL;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, logSql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare mistake_queue removal log")
            }
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_double(statement, 1, now.timeIntervalSince1970)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to log mistake_queue removals")
            }

            try Database.execute(statement: "DELETE FROM mistake_queue WHERE clearedAt IS NULL;", db: handle)
        }
    }
}
