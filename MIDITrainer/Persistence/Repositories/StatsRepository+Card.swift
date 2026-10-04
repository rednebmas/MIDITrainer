import Foundation
import SQLite3

/// One asking of a seeded melody: when it was asked and whether the first
/// attempt was clean.
struct CardAsking: Identifiable, Equatable {
    let id: Int64
    let seed: UInt64
    let askedAt: Date
    let wasCorrect: Bool
}

extension StatsRepository {
    func cardAskings(seed: UInt64) throws -> [CardAsking] {
        try askings(whereClause: "ms.seed = ?") { statement in
            sqlite3_bind_int64(statement, 1, Int64(bitPattern: seed))
        }
    }

    func allSeededAskings() throws -> [CardAsking] {
        try askings(whereClause: "ms.seed IS NOT NULL", bind: { _ in })
    }

    private func askings(whereClause: String, bind: (OpaquePointer) -> Void) throws -> [CardAsking] {
        try db.readWrite { handle in
            let sql = """
            SELECT ms.id, ms.seed, ms.createdAt,
                   MAX(CASE WHEN na.isCorrect = 0 THEN 1 ELSE 0 END) AS hadMistake
            FROM melody_sequence ms
            LEFT JOIN note_attempt na ON na.sequenceId = ms.id
            WHERE \(whereClause)
            GROUP BY ms.id
            ORDER BY ms.createdAt ASC, ms.id ASC;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DatabaseError.statementFailed(message: "Failed to prepare card askings query")
            }
            defer { sqlite3_finalize(statement) }
            bind(statement!)

            var askings: [CardAsking] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                askings.append(CardAsking(
                    id: sqlite3_column_int64(statement, 0),
                    seed: UInt64(bitPattern: sqlite3_column_int64(statement, 1)),
                    askedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 2)),
                    wasCorrect: sqlite3_column_int(statement, 3) == 0
                ))
            }
            return askings
        }
    }
}
