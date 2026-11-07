import Foundation
import SQLite3

nonisolated final class SingResultRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    func save(_ grade: SungNoteGrade, secondsToHold: TimeInterval, drill: SingDrill, targetMidi: Int, at date: Date = Date()) throws {
        try insert(outcome: "graded", drill: drill, targetMidi: targetMidi, at: date) { statement in
            sqlite3_bind_double(statement, 4, grade.centerCents)
            sqlite3_bind_double(statement, 5, grade.zoneShare)
            Self.bind(grade.wobbleCents, to: statement, at: 6)
            sqlite3_bind_double(statement, 7, secondsToHold)
        }
    }

    func saveSkip(drill: SingDrill, targetMidi: Int, at date: Date = Date()) throws {
        try insert(outcome: "skipped", drill: drill, targetMidi: targetMidi, at: date) { statement in
            (4...7).forEach { sqlite3_bind_null(statement, Int32($0)) }
        }
    }

    /// Per-practice-day averages of graded notes for the most recent `limit` days, oldest first.
    func dailyProgress(limit: Int = 14) throws -> [SingDayProgress] {
        try db.readWrite { handle in
            let sql = """
            SELECT DATE(at, 'unixepoch', 'localtime', '-\(PracticeDay.rolloverHour) hours') AS day,
                   AVG(ABS(centerCents)), AVG(wobbleCents), COUNT(*)
            FROM sing_result
            WHERE outcome = 'graded'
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

    private func insert(
        outcome: String, drill: SingDrill, targetMidi: Int, at date: Date,
        bindMeasurements: (OpaquePointer?) -> Void
    ) throws {
        try db.readWrite { handle in
            let sql = """
            INSERT INTO sing_result (outcome, drill, targetMidi, centerCents, zoneShare, wobbleCents, secondsToHold, at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?);
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare sing_result insert")
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_text(statement, 1, outcome, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(statement, 2, drill.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(statement, 3, Int32(targetMidi))
            bindMeasurements(statement)
            sqlite3_bind_double(statement, 8, date.timeIntervalSince1970)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to insert sing_result")
            }
        }
    }

    private static func bind(_ value: Double?, to statement: OpaquePointer?, at index: Int32) {
        if let value {
            sqlite3_bind_double(statement, index, value)
        } else {
            sqlite3_bind_null(statement, index)
        }
    }
}
