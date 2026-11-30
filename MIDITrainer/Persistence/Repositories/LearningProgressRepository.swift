import Foundation

/// Stores how far each learning phrase has got. Two devices can each start the same phrase
/// before they sync, leaving two rows for it: reads take the row that is furthest along and
/// writes bring every row for the phrase to the same state.
nonisolated final class LearningProgressRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    func loadAll() throws -> [LearningProgress] {
        try db.readWrite { handle in
            let sql = """
            SELECT phraseId, chainEnd, chunkEnd, gap, \(SyncSchema.questionClock) - waitingSince
            FROM learning_progress
            ORDER BY chainEnd DESC, chunkEnd DESC, gid ASC;
            """
            var seen: Set<String> = []
            return try SQLStatement(sql, handle).rows().compactMap(Self.progress).filter { seen.insert($0.phraseId).inserted }
        }
    }

    /// Counts the answered question and stores the phrase's new state, its wait starting now.
    func recordAnswer(_ progress: LearningProgress) throws {
        try db.transaction { handle in
            try Database.execute(statement: SyncSchema.tickQuestionClock, db: handle)
            let values: [RowValue] = [
                .text(progress.phraseId), .integer(Int64(progress.chainEnd)),
                .integer(Int64(progress.chunkEnd)), .integer(Int64(progress.gap))
            ]
            try SQLStatement("""
            UPDATE learning_progress
            SET chainEnd = ?2, chunkEnd = ?3, gap = ?4, waitingSince = \(SyncSchema.questionClock)
            WHERE phraseId = ?1;
            """, handle).run(values)
            try SQLStatement("""
            INSERT INTO learning_progress (phraseId, chainEnd, chunkEnd, gap, waitingSince)
            SELECT ?1, ?2, ?3, ?4, \(SyncSchema.questionClock)
            WHERE NOT EXISTS (SELECT 1 FROM learning_progress WHERE phraseId = ?1);
            """, handle).run(values)
        }
    }

    func deleteAll() throws {
        try db.readWrite { handle in
            try Database.execute(statement: "DELETE FROM learning_progress;", db: handle)
        }
    }

    /// Drops the progress of every phrase that is not in `phraseIds`.
    static func prune(keeping phraseIds: [String], _ handle: OpaquePointer) throws {
        let kept = Set(phraseIds)
        let stored = try SQLStatement("SELECT DISTINCT phraseId FROM learning_progress;", handle).rows().compactMap { $0[0].text }
        let delete = try SQLStatement("DELETE FROM learning_progress WHERE phraseId = ?1;", handle)
        for phraseId in stored where !kept.contains(phraseId) {
            try delete.run([.text(phraseId)])
        }
    }

    private static func progress(_ row: [RowValue]) -> LearningProgress? {
        guard let phraseId = row[0].text else { return nil }
        return LearningProgress(
            phraseId: phraseId,
            chainEnd: Int(row[1].integer ?? 0),
            chunkEnd: Int(row[2].integer ?? 0),
            gap: Int(row[3].integer ?? 0),
            questionsWaited: Int(row[4].integer ?? 0)
        )
    }
}
