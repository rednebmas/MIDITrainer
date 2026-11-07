import Foundation
import SQLite3

extension SingResultRepository {
    /// Per-interval totals for every Harmony attempt, in interval order.
    func harmonyIntervalStats() throws -> [HarmonyIntervalStats] {
        try db.readWrite { handle in
            let sql = """
            SELECT intervalSemitones, COUNT(*), SUM(outcome = 'skipped'),
                   AVG(CASE WHEN outcome = 'graded' THEN ABS(centerCents) END),
                   AVG(CASE WHEN outcome = 'graded' THEN secondsToHold END)
            FROM sing_result
            WHERE drill = '\(SingDrill.harmony.rawValue)' AND intervalSemitones IS NOT NULL
            GROUP BY intervalSemitones
            ORDER BY intervalSemitones;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare harmony interval query")
            }
            defer { sqlite3_finalize(statement) }

            var stats: [HarmonyIntervalStats] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let interval = HarmonyInterval(rawValue: Int(sqlite3_column_int(statement, 0))) else { continue }
                stats.append(HarmonyIntervalStats(
                    interval: interval,
                    attempts: Int(sqlite3_column_int(statement, 1)),
                    skips: Int(sqlite3_column_int(statement, 2)),
                    averageMissCents: Self.optionalDouble(statement, 3),
                    averageSecondsToHold: Self.optionalDouble(statement, 4)
                ))
            }
            return stats
        }
    }
}
