import Foundation

nonisolated enum LearningDeckError: Error, Equatable {
    case notADeck(String)
    case unsupportedVersion(Int)
    case missingId(String)
    case duplicateId(String)
    case noPhrases(song: String)
    case noteCount(phrase: String, count: Int)
    case badNote(phrase: String, index: Int)

    var message: String {
        switch self {
        case .notADeck(let reason): "The file is not a learning deck: \(reason)"
        case .unsupportedVersion(let version): "Deck version \(version) is not supported (expected \(LearningDeck.supportedVersion))"
        case .missingId(let place): "\(place) has an empty id or title"
        case .duplicateId(let id): "The id '\(id)' is used more than once"
        case .noPhrases(let song): "Song '\(song)' has no phrases"
        case .noteCount(let phrase, let count): "Phrase '\(phrase)' has \(count) notes (allowed: 1 to \(LearningDeck.maxPhraseNotes))"
        case .badNote(let phrase, let index):
            "Phrase '\(phrase)' note \(index + 1) needs beats above 0 and semitones within ±\(LearningDeck.semitoneLimit)"
        }
    }
}

nonisolated extension LearningDeck {
    /// Reads and checks an import file.
    init(importData: Data) throws {
        do {
            self = try JSONDecoder().decode(LearningDeck.self, from: importData)
        } catch {
            throw LearningDeckError.notADeck(String(describing: error))
        }
        try validate()
    }

    private func validate() throws {
        guard version == Self.supportedVersion else { throw LearningDeckError.unsupportedVersion(version) }
        try Self.requireUnique(songs.map(\.id))
        try Self.requireUnique(phraseIds)
        for song in songs {
            guard !song.id.isBlank, !song.title.isBlank else { throw LearningDeckError.missingId("A song") }
            guard !song.phrases.isEmpty else { throw LearningDeckError.noPhrases(song: song.id) }
            try song.phrases.forEach(Self.validate)
        }
    }

    private static func validate(_ phrase: LearningPhrase) throws {
        guard !phrase.id.isBlank else { throw LearningDeckError.missingId("A phrase") }
        guard (1...maxPhraseNotes).contains(phrase.notes.count) else {
            throw LearningDeckError.noteCount(phrase: phrase.id, count: phrase.notes.count)
        }
        for (index, note) in phrase.notes.enumerated() where note.beats <= 0 || abs(note.semitones) > semitoneLimit {
            throw LearningDeckError.badNote(phrase: phrase.id, index: index)
        }
    }

    private static func requireUnique(_ ids: [String]) throws {
        var seen: Set<String> = []
        for id in ids where !seen.insert(id).inserted {
            throw LearningDeckError.duplicateId(id)
        }
    }
}

private nonisolated extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
