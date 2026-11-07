import Foundation
import SQLite3

nonisolated final class SingResultRepository {
    let db: Database

    init(db: Database) {
        self.db = db
    }

    /// Stores a held or skipped attempt; a silent one ends the drill and isn't a result.
    func save(_ outcome: SingAttemptOutcome, prompt: SingPrompt, drill: SingDrill, at date: Date = Date()) throws {
        switch outcome {
        case .held(let grade, let secondsToHold):
            try insert(outcome: "graded", prompt: prompt, drill: drill, at: date) { statement in
                sqlite3_bind_double(statement, 4, grade.centerCents)
                sqlite3_bind_double(statement, 5, grade.zoneShare)
                Self.bind(grade.wobbleCents, to: statement, at: 6)
                sqlite3_bind_double(statement, 7, secondsToHold)
            }
        case .skipped:
            try insert(outcome: "skipped", prompt: prompt, drill: drill, at: date) { statement in
                (4...7).forEach { sqlite3_bind_null(statement, Int32($0)) }
            }
        case .silent:
            return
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
                    averageWobbleCents: Self.optionalDouble(statement, 2),
                    noteCount: Int(sqlite3_column_int(statement, 3))
                ))
            }
            return days.reversed()
        }
    }

    private func insert(
        outcome: String, prompt: SingPrompt, drill: SingDrill, at date: Date,
        bindMeasurements: (OpaquePointer?) -> Void
    ) throws {
        try db.readWrite { handle in
            let sql = """
            INSERT INTO sing_result (outcome, drill, targetMidi, centerCents, zoneShare, wobbleCents, secondsToHold,
                                     at, intervalSemitones, direction)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare sing_result insert")
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_text(statement, 1, outcome, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(statement, 2, drill.rawValue, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(statement, 3, Int32(prompt.target))
            bindMeasurements(statement)
            sqlite3_bind_double(statement, 8, date.timeIntervalSince1970)
            Self.bind(prompt.harmony.map { Double($0.interval.semitones) }, to: statement, at: 9)
            if let harmony = prompt.harmony {
                sqlite3_bind_text(statement, 10, harmony.directionWord, -1, SQLITE_TRANSIENT)
            } else {
                sqlite3_bind_null(statement, 10)
            }

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to insert sing_result")
            }
        }
    }

    static func optionalDouble(_ statement: OpaquePointer?, _ column: Int32) -> Double? {
        sqlite3_column_type(statement, column) == SQLITE_NULL ? nil : sqlite3_column_double(statement, column)
    }

    private static func bind(_ value: Double?, to statement: OpaquePointer?, at index: Int32) {
        if let value {
            sqlite3_bind_double(statement, index, value)
        } else {
            sqlite3_bind_null(statement, index)
        }
    }
}
