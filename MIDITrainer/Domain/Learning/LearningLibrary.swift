import Foundation

/// A phrase with the song it belongs to and its place in that song (1 is the first phrase).
nonisolated struct LearningEntry: Equatable {
    let song: LearningSong
    let phrase: LearningPhrase
    let position: Int
}

/// A run of consecutive notes from one phrase: what a single learning question asks.
nonisolated struct LearningExcerpt: Equatable {
    let entry: LearningEntry
    let range: Range<Int>

    var notes: [LearningNote] { Array(entry.phrase.notes[range]) }
    var seed: UInt64 { LearningSeed(phraseId: entry.phrase.id, range: range).seed }
    var sourceId: String { "learning:\(entry.phrase.id):\(range.lowerBound):\(range.count)" }

    var title: String {
        let phrase = "\(entry.song.title), phrase \(entry.position)"
        guard range.count < entry.phrase.notes.count else { return phrase }
        return "\(phrase), notes \(range.lowerBound + 1)-\(range.upperBound) of \(entry.phrase.notes.count)"
    }
}

/// The deck laid out for practice: every phrase in the order it is learned (songs in file
/// order, phrases by `order`), found by the phrase key a seed carries.
nonisolated struct LearningLibrary: Equatable {
    static let empty = LearningLibrary(deck: .empty)

    let deck: LearningDeck
    let entries: [LearningEntry]
    private let indexByKey: [UInt64: Int]

    init(deck: LearningDeck) {
        self.deck = deck
        entries = deck.songs.flatMap { song in
            song.phrases.sorted { $0.order < $1.order }.enumerated().map {
                LearningEntry(song: song, phrase: $1, position: $0 + 1)
            }
        }
        indexByKey = Dictionary(
            entries.enumerated().map { (LearningSeed.key(for: $1.phrase.id), $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    func entry(forKey phraseKey: UInt64) -> LearningEntry? {
        indexByKey[phraseKey].map { entries[$0] }
    }

    func excerpt(for seed: UInt64) -> LearningExcerpt? {
        let parts = LearningSeed(seed: seed)
        guard let entry = entry(forKey: parts.phraseKey),
              !parts.range.isEmpty, parts.range.upperBound <= entry.phrase.notes.count else { return nil }
        return LearningExcerpt(entry: entry, range: parts.range)
    }
}
