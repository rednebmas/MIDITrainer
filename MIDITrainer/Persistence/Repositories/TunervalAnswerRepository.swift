import Foundation
import SQLite3

nonisolated struct TunervalAnswerRecord: Sendable {
    let question: TunervalQuestion
    let given: TunervalAnswer
    let secondsToAnswer: Double
    let noteRange: ClosedRange<Int>
    let sound: TunervalSound
    let at: Date
}

nonisolated final class TunervalAnswerRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    @discardableResult
    func save(_ record: TunervalAnswerRecord) throws -> Int64 {
        try db.readWrite { handle in
            let sql = """
            INSERT INTO tunerval_answer (at, intervalSemitones, referenceMidi, questionCents, correctAnswer, givenAnswer,
                isCorrect, difficultyCents, secondsToAnswer, referenceSeconds, questionSeconds, referenceLoudness,
                questionLoudness, rangeLow, rangeHigh, sound)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """
            let statement = try Self.prepare(sql, handle)
            defer { sqlite3_finalize(statement) }
            Self.bind(record, to: statement)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to insert tunerval_answer")
            }
            return db.lastInsertedRowID(db: handle)
        }
    }

    func setListensAfterMiss(_ count: Int, forAnswer id: Int64) throws {
        try db.readWrite { handle in
            let statement = try Self.prepare("UPDATE tunerval_answer SET listensAfterMiss = ? WHERE id = ?;", handle)
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_int(statement, 1, Int32(count))
            sqlite3_bind_int64(statement, 2, id)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.statementFailed(message: "Failed to update tunerval_answer listens")
            }
        }
    }

    /// Answers at or after `date`, oldest first.
    func entries(since date: Date = .distantPast) throws -> [TunervalHistoryEntry] {
        try db.readWrite { handle in
            let sql = """
            SELECT id, at, intervalSemitones, difficultyCents, correctAnswer, givenAnswer, secondsToAnswer, listensAfterMiss
            FROM tunerval_answer WHERE at >= ? ORDER BY at, id;
            """
            let statement = try Self.prepare(sql, handle)
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_double(statement, 1, date.timeIntervalSince1970)
            var entries: [TunervalHistoryEntry] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                if let entry = Self.entry(from: statement) { entries.append(entry) }
            }
            return entries
        }
    }

    /// Practice days (4am rollover) with at least `goal` answers.
    func daysMeetingGoal(_ goal: Int) throws -> Int {
        try db.readWrite { handle in
            let sql = """
            SELECT COUNT(*) FROM (
                SELECT DATE(at, 'unixepoch', 'localtime', '-\(PracticeDay.rolloverHour) hours') AS day
                FROM tunerval_answer GROUP BY day HAVING COUNT(*) >= ?
            );
            """
            let statement = try Self.prepare(sql, handle)
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_int(statement, 1, Int32(goal))
            return sqlite3_step(statement) == SQLITE_ROW ? Int(sqlite3_column_int(statement, 0)) : 0
        }
    }

    private static func prepare(_ sql: String, _ handle: OpaquePointer) throws -> OpaquePointer? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.statementFailed(message: String(cString: sqlite3_errmsg(handle)))
        }
        return statement
    }

    private static func bind(_ record: TunervalAnswerRecord, to statement: OpaquePointer?) {
        let question = record.question
        sqlite3_bind_double(statement, 1, record.at.timeIntervalSince1970)
        sqlite3_bind_int(statement, 2, Int32(question.interval))
        sqlite3_bind_int(statement, 3, Int32(question.referenceMidi))
        sqlite3_bind_double(statement, 4, (question.question.pitch - question.reference.pitch) * 100)
        sqlite3_bind_text(statement, 5, question.answer.rawValue, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(statement, 6, record.given.rawValue, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(statement, 7, record.given == question.answer ? 1 : 0)
        sqlite3_bind_double(statement, 8, question.offsetCents)
        sqlite3_bind_double(statement, 9, record.secondsToAnswer)
        sqlite3_bind_double(statement, 10, question.reference.seconds)
        sqlite3_bind_double(statement, 11, question.question.seconds)
        sqlite3_bind_double(statement, 12, question.reference.loudness)
        sqlite3_bind_double(statement, 13, question.question.loudness)
        sqlite3_bind_int(statement, 14, Int32(record.noteRange.lowerBound))
        sqlite3_bind_int(statement, 15, Int32(record.noteRange.upperBound))
        sqlite3_bind_text(statement, 16, record.sound.rawValue, -1, SQLITE_TRANSIENT)
    }

    private static func entry(from statement: OpaquePointer?) -> TunervalHistoryEntry? {
        guard let correct = answer(statement, 4), let given = answer(statement, 5) else { return nil }
        return TunervalHistoryEntry(
            id: sqlite3_column_int64(statement, 0),
            at: Date(timeIntervalSince1970: sqlite3_column_double(statement, 1)),
            interval: Int(sqlite3_column_int(statement, 2)),
            difficultyCents: sqlite3_column_double(statement, 3),
            correctAnswer: correct,
            givenAnswer: given,
            secondsToAnswer: sqlite3_column_double(statement, 6),
            listensAfterMiss: Int(sqlite3_column_int(statement, 7))
        )
    }

    private static func answer(_ statement: OpaquePointer?, _ column: Int32) -> TunervalAnswer? {
        sqlite3_column_text(statement, column).flatMap { TunervalAnswer(rawValue: String(cString: $0)) }
    }
}
