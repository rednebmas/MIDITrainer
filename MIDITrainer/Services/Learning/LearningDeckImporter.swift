import Foundation

/// What became of the last import file, written next to it for whoever pushed the file.
nonisolated struct LearningDeckImportStatus: Codable, Equatable {
    let ok: Bool
    let at: Date
    let songs: Int
    let phrases: Int
    let error: String?
}

/// Takes a deck file dropped into the app's Documents folder (scripts/push-learning-deck.sh puts
/// it there), stores it as the deck, and removes it. The file's modification time dates the
/// deck, so a file that is read late, or read twice, can never replace a deck written after it.
nonisolated struct LearningDeckImporter {
    static let fileName = "learning-deck.json"
    static let statusFileName = "learning-deck-status.json"
    static let olderThanCurrentMessage = "A deck written after this file is already in place, so this file was left out"

    let directory: URL
    let repository: LearningDeckRepository

    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
    }

    /// Returns true when a waiting file changed the deck.
    @discardableResult
    func importPending(now: Date = Date()) -> Bool {
        let file = directory.appendingPathComponent(Self.fileName)
        guard let data = try? Data(contentsOf: file) else { return false }
        let writtenAt = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? now
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            let deck = try LearningDeck(importData: data)
            let outcome = try repository.replace(with: deck, writtenAt: writtenAt)
            let error = outcome == .olderThanCurrent ? Self.olderThanCurrentMessage : nil
            write(LearningDeckImportStatus(ok: error == nil, at: now, songs: deck.songs.count, phrases: deck.phraseIds.count, error: error))
            return outcome == .replaced
        } catch {
            let reason = (error as? LearningDeckError)?.message ?? String(describing: error)
            write(LearningDeckImportStatus(ok: false, at: now, songs: 0, phrases: 0, error: reason))
            return false
        }
    }

    private func write(_ status: LearningDeckImportStatus) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(status).write(to: directory.appendingPathComponent(Self.statusFileName), options: .atomic)
    }
}
