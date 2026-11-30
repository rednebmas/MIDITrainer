import XCTest
@testable import MIDITrainer

final class LearningDeckImportTests: XCTestCase {
    private func deckJSON(_ songs: String, version: Int = 1) -> Data {
        Data(#"{"version": \#(version), "songs": [\#(songs)]}"#.utf8)
    }

    private func song(id: String = "s", title: String = "S", mode: String = "major", phrases: String) -> String {
        #"{"id": "\#(id)", "title": "\#(title)", "mode": "\#(mode)", "phrases": [\#(phrases)]}"#
    }

    private func phrase(id: String = "p", notes: String = #"{"semitones": 0, "beats": 1}"#) -> String {
        #"{"id": "\#(id)", "order": 1, "notes": [\#(notes)]}"#
    }

    private func assertRejected(_ data: Data, _ expected: LearningDeckError, line: UInt = #line) {
        XCTAssertThrowsError(try LearningDeck(importData: data), line: line) { error in
            XCTAssertEqual(error as? LearningDeckError, expected, line: line)
        }
    }

    func testSampleFileParsesIntoSongsPhrasesAndNotes() throws {
        let deck = try LearningDeck(importData: LearningFixture.sampleData)

        XCTAssertEqual(deck.songs.map(\.id), ["twinkle", "sample-minor-riff"])
        XCTAssertEqual(deck.songs.map(\.mode), [.major, .minor])
        XCTAssertEqual(deck.phraseIds, ["twinkle-01", "twinkle-02", "twinkle-03", "sample-minor-riff-01"])
        XCTAssertEqual(deck.songs[0].phrases[0].notes.count, 14)
        XCTAssertEqual(deck.songs[1].phrases[0].notes[6], LearningNote(semitones: 12, beats: 1.5))
        XCTAssertEqual(deck.songs[1].phrases[0].notes[7].semitones, -2)
    }

    func testADeckWithNoSongsIsValidAndEmptiesTheDeck() throws {
        XCTAssertEqual(try LearningDeck(importData: deckJSON("")), .empty)
    }

    func testAFileThatIsNotADeckIsRejected() {
        XCTAssertThrowsError(try LearningDeck(importData: Data("[1, 2]".utf8))) { error in
            guard case .notADeck = error as? LearningDeckError else { return XCTFail("\(error)") }
        }
        XCTAssertThrowsError(try LearningDeck(importData: deckJSON(song(mode: "lydian", phrases: phrase())))) { error in
            guard case .notADeck = error as? LearningDeckError else { return XCTFail("\(error)") }
        }
    }

    func testAnUnknownVersionIsRejected() {
        assertRejected(deckJSON(song(phrases: phrase()), version: 2), .unsupportedVersion(2))
    }

    func testIdsMustBePresentAndUnique() {
        assertRejected(deckJSON(song(id: " ", phrases: phrase())), .missingId("A song"))
        assertRejected(deckJSON(song(phrases: phrase(id: ""))), .missingId("A phrase"))
        assertRejected(deckJSON(song(phrases: phrase()) + "," + song(phrases: phrase(id: "q"))), .duplicateId("s"))
        let samePhraseInTwoSongs = song(id: "a", phrases: phrase()) + "," + song(id: "b", phrases: phrase())
        assertRejected(deckJSON(samePhraseInTwoSongs), .duplicateId("p"))
    }

    func testEverySongNeedsPhrasesAndEveryPhraseNeedsNotes() {
        assertRejected(deckJSON(song(phrases: "")), .noPhrases(song: "s"))
        assertRejected(deckJSON(song(phrases: phrase(notes: ""))), .noteCount(phrase: "p", count: 0))
        let tooLong = Array(repeating: #"{"semitones": 0, "beats": 1}"#, count: 256).joined(separator: ",")
        assertRejected(deckJSON(song(phrases: phrase(notes: tooLong))), .noteCount(phrase: "p", count: 256))
    }

    func testNotesNeedALengthAndAPlayablePitch() {
        let silent = #"{"semitones": 0, "beats": 1}, {"semitones": 2, "beats": 0}"#
        assertRejected(deckJSON(song(phrases: phrase(notes: silent))), .badNote(phrase: "p", index: 1))
        assertRejected(deckJSON(song(phrases: phrase(notes: #"{"semitones": 49, "beats": 1}"#))), .badNote(phrase: "p", index: 0))
    }

    func testEveryRejectionExplainsItself() {
        XCTAssertTrue(LearningDeckError.duplicateId("verse-1").message.contains("verse-1"))
        XCTAssertTrue(LearningDeckError.badNote(phrase: "verse-1", index: 2).message.contains("note 3"))
    }
}
