import Foundation

/// What `LearningDeckRepository.replace` did with a deck.
nonisolated enum LearningDeckReplacement: Equatable {
    case replaced
    case alreadyCurrent
    /// A deck written later is in place, so this one was left out.
    case olderThanCurrent
}

/// Stores the learning deck. Each import is one row holding the whole deck with the time its
/// file was written, and the newest one on any of the account's devices is the deck.
nonisolated final class LearningDeckRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    static func live() -> LearningDeckRepository {
        do {
            return LearningDeckRepository(db: try Database())
        } catch {
            fatalError("Failed to open database: \(error)")
        }
    }

    func latest() throws -> LearningDeck? {
        try db.readWrite { try Self.latest($0)?.deck }
    }

    /// Makes `deck`, written at `date`, the deck: older imports go, and so does the progress of
    /// every phrase the new deck doesn't have. Phrases that stay keep their progress.
    @discardableResult
    func replace(with deck: LearningDeck, writtenAt date: Date = Date()) throws -> LearningDeckReplacement {
        let json = String(decoding: try JSONEncoder().encode(deck), as: UTF8.self)
        return try db.transaction { handle in
            if let current = try Self.latest(handle) {
                guard current.deck != deck else { return .alreadyCurrent }
                guard current.writtenAt < date else { return .olderThanCurrent }
            }
            try Database.execute(statement: "DELETE FROM learning_deck;", db: handle)
            try SQLStatement("INSERT INTO learning_deck (deckJson, writtenAt) VALUES (?1, ?2);", handle)
                .run([.text(json), .real(date.timeIntervalSince1970)])
            try LearningProgressRepository.prune(keeping: deck.phraseIds, handle)
            return .replaced
        }
    }

    private static func latest(_ handle: OpaquePointer) throws -> (deck: LearningDeck, writtenAt: Date)? {
        let sql = "SELECT deckJson, writtenAt FROM learning_deck ORDER BY writtenAt DESC, gid DESC LIMIT 1;"
        guard let row = try SQLStatement(sql, handle).rows().first, let json = row[0].text, let writtenAt = row[1].double,
              let deck = try? JSONDecoder().decode(LearningDeck.self, from: Data(json.utf8)) else { return nil }
        return (deck, Date(timeIntervalSince1970: writtenAt))
    }
}
