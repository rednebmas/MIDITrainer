import Foundation

/// One note of a phrase: its pitch as semitones above the tonic and its length in quarter-note beats.
nonisolated struct LearningNote: Codable, Equatable {
    let semitones: Int
    let beats: Double
}

nonisolated struct LearningPhrase: Codable, Equatable {
    let id: String
    let order: Int
    let notes: [LearningNote]
}

nonisolated enum LearningMode: String, Codable {
    case major
    case minor
}

nonisolated struct LearningSong: Codable, Equatable {
    let id: String
    let title: String
    let mode: LearningMode
    let phrases: [LearningPhrase]

    var semitoneRange: ClosedRange<Int> {
        let semitones = phrases.flatMap(\.notes).map(\.semitones)
        return (semitones.min() ?? 0)...(semitones.max() ?? 0)
    }
}

/// The songs being learned, in the shape of the import file. docs/plans/learning-melody-bank.md
/// describes the format.
nonisolated struct LearningDeck: Codable, Equatable {
    static let supportedVersion = 1
    static let maxPhraseNotes = 255
    static let semitoneLimit = 48
    static let empty = LearningDeck(version: supportedVersion, songs: [])

    let version: Int
    let songs: [LearningSong]

    var phraseIds: [String] {
        songs.flatMap(\.phrases).map(\.id)
    }
}
