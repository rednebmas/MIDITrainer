import XCTest
@testable import MIDITrainer

final class CardsDraftTests: XCTestCase {
    private let job = """
    {"stage":"building","song":{"title":"Stand By Me","artist":"Ben E. King","key":"A","patterns":[],"cards":[
      {"type":"Chord Memory","prompt":"[Verse / Chorus] Stand By Me","chords":["A","F#m","D","E"],"key":"A","notation":"chordNames","patternId":"A","invalidChords":[]},
      {"type":"Chord Memory","prompt":"ii-V-I in C","chords":["Dm7","Gx","Cmaj7"],"key":"C","notation":"chordNames","patternId":"B","invalidChords":["Gx"]},
      {"type":"Sheet Music","prompt":"[Verse · Melody] Stand By Me","question":{"key":"A","voices":[{"staff":"Treble","stack":[{"notes":[{"name":"C#","octave":5}],"duration":"q"}]}]},"problems":[]}
    ]}}
    """

    private func draft() throws -> CardsDraft {
        try XCTUnwrap(JSONDecoder().decode(CardsDraftJob.self, from: Data(job.utf8)).song)
    }

    func testCardsSplitThePromptIntoSectionAndTitle() throws {
        let cards = try draft().cards
        XCTAssertEqual(cards[0].section, "Verse / Chorus")
        XCTAssertEqual(cards[0].title, "Stand By Me")
        XCTAssertEqual(cards[0].chords, ["A", "F#m", "D", "E"])
        XCTAssertNil(cards[1].section)
        XCTAssertEqual(cards[1].title, "ii-V-I in C")
        XCTAssertEqual(cards[2].type, .sheetMusic)
        XCTAssertEqual(cards[2].key, "A")
    }

    func testCardsWithProblemsStartUnchosen() throws {
        let draft = try draft()
        XCTAssertEqual(draft.cards[1].problems, ["Unknown chord Gx"])
        XCTAssertEqual(draft.usableCards, [0, 2])
    }

    func testCardsAreSentBackExactlyAsReceived() throws {
        let cards = try draft().cards
        let sent = try JSONDecoder().decode([JSONValue].self, from: JSONEncoder().encode(cards))
        let received = try JSONDecoder().decode(JSONValue.self, from: Data(job.utf8))
        XCTAssertEqual(JSONValue.array(sent), received["song"]?["cards"])
    }

    func testRequestJoinsTheConversationAndNamesAPhotoOnlyRequest() {
        let followUp = CardsDraftRequest(messages: ["Hotel California", "skip the bridge"], options: CardsDraftOptions(), image: nil)
        XCTAssertEqual(followUp.text, "Hotel California\n\nskip the bridge")
        XCTAssertEqual(followUp.cardTypes, [.chordMemory])
        let photoOnly = CardsDraftRequest(messages: [], options: CardsDraftOptions(), image: "data:image/jpeg;base64,AA==")
        XCTAssertEqual(photoOnly.text, CardsDraftRequest.photoOnlyText)
    }

    func testAtLeastOneCardTypeStaysOn() {
        var options = CardsDraftOptions()
        options.toggle(.chordMemory)
        XCTAssertEqual(options.cardTypes, [.chordMemory])
        options.toggle(.sheetMusic)
        options.toggle(.chordMemory)
        XCTAssertEqual(options.cardTypes, [.sheetMusic])
    }

    func testOnlyDecksInYourOwnCoursesCanTakeCards() {
        let shared = CardsCourse(id: "s", name: "Intervals", deckIDs: [])
        let mine = CardsCourse(id: "m", name: "My Songs", deckIDs: [], ownerID: "u")
        let builtIn = CardsDeck(id: "a", name: "All Intervals", section: nil, cardCount: 3)
        let own = CardsDeck(id: "b", name: "Pop", section: nil, cardCount: 3)
        var crate = CardsCrate()
        crate.shelves = [CardsShelf(course: shared, decks: [builtIn]), CardsShelf(course: mine, decks: [own])]
        crate.summariesLoaded = true
        XCTAssertFalse(crate.canEdit(builtIn))
        XCTAssertEqual(crate.suggestedDestination, own)
    }
}
