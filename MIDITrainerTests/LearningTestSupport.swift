import XCTest
@testable import MIDITrainer

enum LearningFixture {
    static var sampleData: Data {
        let url = Bundle(for: LearningDeckImportTests.self).url(forResource: "learning-deck-sample", withExtension: "json")!
        return try! Data(contentsOf: url)
    }

    static var sample: LearningDeck {
        try! LearningDeck(importData: sampleData)
    }

    /// A one-song deck of scale-run phrases: `noteCounts` gives each phrase's length.
    static func deck(song: String = "song", noteCounts: [Int]) -> LearningDeck {
        LearningDeck(version: 1, songs: [self.song(song, noteCounts: noteCounts)])
    }

    static func song(_ id: String, noteCounts: [Int]) -> LearningSong {
        let phrases = noteCounts.enumerated().map { index, count in
            LearningPhrase(
                id: "\(id)-\(index + 1)",
                order: index + 1,
                notes: (0..<count).map { LearningNote(semitones: $0 % 12, beats: 1) }
            )
        }
        return LearningSong(id: id, title: id.capitalized, mode: .major, phrases: phrases)
    }

    static func database() -> Database {
        try! Database(path: NSTemporaryDirectory() + "learning_\(UUID().uuidString).sqlite")
    }
}

extension NextQuestion {
    var seed: UInt64? {
        if case .fresh(let seed) = self { return seed }
        return nil
    }
}
