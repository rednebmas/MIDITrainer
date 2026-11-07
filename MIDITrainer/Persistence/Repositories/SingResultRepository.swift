import Foundation
import SQLite3

nonisolated final class SingResultRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    func save(_ grade: SungNoteGrade, drill: SingDrill, targetMidi: Int, at date: Date = Date()) throws {
        try db.readWrite { handle in
            let sql = """
            INSERT INTO sing_result (drill, targetMidi, centerCents, zoneShare, wobbleCents, at)
            VALUES (?, ?, ?, ?, ?, ?);
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare sing_result insert")
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_text(statement, 1, drill.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(statement, 2, Int32(targetMidi))
            sqlite3_bind_double(statement, 3, grade.centerCents)
            sqlite3_bind_double(statement, 4, grade.zoneShare)
            if let wobble = grade.wobbleCents {
                sqlite3_bind_double(statement, 5, wobble)
            } else {
                sqlite3_bind_null(statement, 5)
            }
            sqlite3_bind_double(statement, 6, date.timeIntervalSince1970)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to insert sing_result")
            }
        }
    }

    /// Per-practice-day averages for the most recent `limit` days sung, oldest first.
    func dailyProgress(limit: Int = 14) throws -> [SingDayProgress] {
        try db.readWrite { handle in
            let sql = """
            SELECT DATE(at, 'unixepoch', 'localtime', '-\(PracticeDay.rolloverHour) hours') AS day,
                   AVG(ABS(centerCents)), AVG(wobbleCents), COUNT(*)
            FROM sing_result
            GROUP BY day
            ORDER BY day DESC
            LIMIT ?;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare sing progress query")
            }
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_int(statement, 1, Int32(limit))

            var days: [SingDayProgress] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let text = sqlite3_column_text(statement, 0),
                      let day = PracticeDay.date(fromIdentifier: String(cString: text)) else { continue }
                days.append(SingDayProgress(
                    day: day,
                    averageMissCents: sqlite3_column_double(statement, 1),
                    averageWobbleCents: sqlite3_column_type(statement, 2) == SQLITE_NULL ? nil : sqlite3_column_double(statement, 2),
                    noteCount: Int(sqlite3_column_int(statement, 3))
                ))
            }
            return days.reversed()
        }
    }
}
