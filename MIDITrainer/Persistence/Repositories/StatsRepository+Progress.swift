import Foundation
import SQLite3

struct DailyProgressPoint: Identifiable {
    let day: Date
    let questionCount: Int
    let firstTryCount: Int

    var id: Date { day }

    var accuracy: Double {
        guard questionCount > 0 else { return 0 }
        return Double(firstTryCount) / Double(questionCount)
    }
}

struct ProgressSummary {
    let totalQuestions: Int
    let daysPracticed: Int
    let lifetimeFirstTryRate: Double?
}

extension StatsRepository {
    /// Questions answered and first-try successes per practice day (4am rollover), oldest first.
    func dailyProgress() throws -> [DailyProgressPoint] {
        try db.readWrite { handle in
            let sql = """
            WITH mistakes AS (
                SELECT sequenceId, MAX(CASE WHEN isCorrect = 0 THEN 1 ELSE 0 END) as hadMistake
                FROM note_attempt
                GROUP BY sequenceId
            )
            SELECT DATE(ms.createdAt, 'unixepoch', 'localtime', '-\(PracticeDay.rolloverHour) hours') as day,
                   COUNT(*) as total,
                   SUM(CASE WHEN COALESCE(mistakes.hadMistake, 0) = 0 THEN 1 ELSE 0 END) as firstTry
            FROM melody_sequence ms
            LEFT JOIN mistakes ON mistakes.sequenceId = ms.id
            GROUP BY day
            ORDER BY day;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare daily progress query")
            }
            defer { sqlite3_finalize(statement) }

            var points: [DailyProgressPoint] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let dayText = sqlite3_column_text(statement, 0),
                      let day = PracticeDay.date(fromIdentifier: String(cString: dayText)) else { continue }
                points.append(DailyProgressPoint(
                    day: day,
                    questionCount: Int(sqlite3_column_int(statement, 1)),
                    firstTryCount: Int(sqlite3_column_int(statement, 2))
                ))
            }
            return points
        }
    }
}

extension ProgressSummary {
    init(dailyProgress: [DailyProgressPoint]) {
        let total = dailyProgress.reduce(0) { $0 + $1.questionCount }
        let firstTry = dailyProgress.reduce(0) { $0 + $1.firstTryCount }
        self.init(
            totalQuestions: total,
            daysPracticed: dailyProgress.count,
            lifetimeFirstTryRate: total > 0 ? Double(firstTry) / Double(total) : nil
        )
    }
}
