import Foundation

// Checks a learning deck import file with the app's own reader, so a file that passes here is
// one the app will take. Built and run by scripts/push-learning-deck.sh.

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data("✗ \(message)\n".utf8))
    exit(code)
}

guard CommandLine.arguments.count == 2 else { fail("usage: check-learning-deck <deck.json>", code: 2) }
let path = CommandLine.arguments[1]
guard let data = FileManager.default.contents(atPath: path) else { fail("\(path) can't be read", code: 2) }

do {
    let deck = try LearningDeck(importData: data)
    print("✓ \(deck.songs.count) songs, \(deck.phraseIds.count) phrases")
    for song in deck.songs {
        let notes = song.phrases.map(\.notes.count)
        print("  \(song.id) (\(song.mode.rawValue)): phrases of \(notes.map(String.init).joined(separator: ", ")) notes")
    }
} catch let error as LearningDeckError {
    fail(error.message, code: 1)
} catch {
    fail(String(describing: error), code: 1)
}
