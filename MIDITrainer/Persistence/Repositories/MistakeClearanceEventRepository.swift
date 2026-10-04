import Foundation
import SQLite3

/// Repository for the append-only clearance event log.
nonisolated final class MistakeClearanceEventRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    func record(_ event: MistakeClearanceEvent) throws {
        try record([event])
    }

    func record(_ events: [MistakeClearanceEvent]) throws {
        guard !events.isEmpty else { return }
        try db.readWrite { handle in
            let sql = """
            INSERT INTO mistake_clearance_event (mistakeId, seed, at, kind, clearanceAfter, clearanceUnit, backfilled)
            VALUES (?, ?, ?, ?, ?, ?, ?);
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare clearance event insert")
            }
            defer { sqlite3_finalize(statement) }

            try Database.execute(statement: "BEGIN TRANSACTION;", db: handle)
            do {
                for event in events {
                    if let mistakeId = event.mistakeId {
                        sqlite3_bind_int64(statement, 1, mistakeId)
                    } else {
                        sqlite3_bind_null(statement, 1)
                    }
                    sqlite3_bind_int64(statement, 2, Int64(bitPattern: event.seed))
                    sqlite3_bind_double(statement, 3, event.at.timeIntervalSince1970)
                    sqlite3_bind_text(statement, 4, event.kind.rawValue, -1, SQLITE_TRANSIENT)
                    if let clearanceAfter = event.clearanceAfter {
                        sqlite3_bind_int(statement, 5, Int32(clearanceAfter))
                    } else {
                        sqlite3_bind_null(statement, 5)
                    }
                    if let clearanceUnit = event.clearanceUnit {
                        sqlite3_bind_int(statement, 6, Int32(clearanceUnit))
                    } else {
                        sqlite3_bind_null(statement, 6)
                    }
                    sqlite3_bind_int(statement, 7, event.backfilled ? 1 : 0)

                    guard sqlite3_step(statement) == SQLITE_DONE else {
                        throw DatabaseError.statementFailed(message: "Failed to insert clearance event")
                    }
                    sqlite3_reset(statement)
                }
                try Database.execute(statement: "COMMIT;", db: handle)
            } catch {
                try? Database.execute(statement: "ROLLBACK;", db: handle)
                throw error
            }
        }
    }

    func loadAll() throws -> [MistakeClearanceEvent] {
        try select(whereClause: nil, bind: { _ in })
    }

    func events(seed: UInt64) throws -> [MistakeClearanceEvent] {
        try select(whereClause: "seed = ?") { statement in
            sqlite3_bind_int64(statement, 1, Int64(bitPattern: seed))
        }
    }

    func hasEvents() throws -> Bool {
        try db.readWrite { handle in
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, "SELECT EXISTS(SELECT 1 FROM mistake_clearance_event);", -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare clearance event exists query")
            }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw DatabaseError.statementFailed(message: "Failed to read clearance event exists row")
            }
            return sqlite3_column_int(statement, 0) == 1
        }
    }

    private func select(whereClause: String?, bind: (OpaquePointer) -> Void) throws -> [MistakeClearanceEvent] {
        try db.readWrite { handle in
            var sql = "SELECT mistakeId, seed, at, kind, clearanceAfter, clearanceUnit, backfilled FROM mistake_clearance_event"
            if let whereClause {
                sql += " WHERE \(whereClause)"
            }
            sql += " ORDER BY at ASC, id ASC;"

            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare clearance event select")
            }
            defer { sqlite3_finalize(statement) }
            bind(statement!)

            var events: [MistakeClearanceEvent] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let kindPtr = sqlite3_column_text(statement, 3),
                      let kind = MistakeClearanceEvent.Kind(rawValue: String(cString: kindPtr)) else { continue }
                let mistakeId: Int64? = sqlite3_column_type(statement, 0) == SQLITE_NULL
                    ? nil
                    : sqlite3_column_int64(statement, 0)
                let clearanceAfter: Int? = sqlite3_column_type(statement, 4) == SQLITE_NULL
                    ? nil
                    : Int(sqlite3_column_int(statement, 4))
                let clearanceUnit: Int? = sqlite3_column_type(statement, 5) == SQLITE_NULL
                    ? nil
                    : Int(sqlite3_column_int(statement, 5))
                events.append(MistakeClearanceEvent(
                    mistakeId: mistakeId,
                    seed: UInt64(bitPattern: sqlite3_column_int64(statement, 1)),
                    at: Date(timeIntervalSince1970: sqlite3_column_double(statement, 2)),
                    kind: kind,
                    clearanceAfter: clearanceAfter,
                    clearanceUnit: clearanceUnit,
                    backfilled: sqlite3_column_int(statement, 6) == 1
                ))
            }
            return events
        }
    }
}
