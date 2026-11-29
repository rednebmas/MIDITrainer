import Foundation

nonisolated struct CardsShelf: Identifiable {
    let course: CardsCourse
    let decks: [CardsDeck]

    var id: String { course.id }

    init(course: CardsCourse, decks: [CardsDeck]) {
        self.course = course
        self.decks = CardsDeckSection.grouping(decks, orderedBy: course.deckIDs).flatMap(\.decks)
    }
}

nonisolated struct CardsTurntable {
    let course: CardsCourse
    let deck: CardsDeck
    let summary: CardsDeckSummary?
}

nonisolated struct CardsCrate {
    var shelves: [CardsShelf] = []
    var summaries: [String: CardsDeckSummary] = [:]
    var summariesLoaded = false

    var decks: [CardsDeck] { shelves.flatMap(\.decks) }

    var editableShelves: [CardsShelf] { shelves.filter(\.course.isEditable) }

    func canEdit(_ deck: CardsDeck) -> Bool {
        course(of: deck)?.isEditable == true
    }

    var suggestedDestination: CardsDeck? {
        let playing = turntable?.deck
        return playing.flatMap { canEdit($0) ? $0 : nil } ?? editableShelves.flatMap(\.decks).first
    }

    func course(of deck: CardsDeck) -> CardsCourse? {
        shelves.first { $0.decks.contains(deck) }?.course
    }

    var turntable: CardsTurntable? {
        guard summariesLoaded else { return nil }
        let all = shelves.flatMap { shelf in
            shelf.decks.map { CardsTurntable(course: shelf.course, deck: $0, summary: summaries[$0.id]) }
        }
        let played = all.filter { $0.summary?.lastPlayed != nil }
        return played.max { $0.summary?.lastPlayed ?? .distantPast < $1.summary?.lastPlayed ?? .distantPast } ?? all.first
    }
}
