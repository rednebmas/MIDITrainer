import Foundation
import SQLite3

extension StatsRepository {
    /// Distinct practice-day identifiers ("yyyy-MM-dd", 4am rollover) on which
    /// at least one question was asked.
    func practiceDays() throws -> Set<String> {
        try db.readWrite { handle in
            let sql = """
            SELECT DISTINCT DATE(createdAt, 'unixepoch', 'localtime', '-\(PracticeDay.rolloverHour) hours')
            FROM melody_sequence;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare practice days query")
            }
            defer { sqlite3_finalize(statement) }

            var days: Set<String> = []
            while sqlite3_step(statement) == SQLITE_ROW {
                if let text = sqlite3_column_text(statement, 0) {
                    days.insert(String(cString: text))
                }
            }
            return days
        }
    }
}
