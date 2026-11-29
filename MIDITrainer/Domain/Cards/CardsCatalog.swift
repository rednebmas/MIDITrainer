import Foundation

nonisolated struct CardsCourse: Decodable, Hashable, Identifiable {
    let id: String
    let name: String
    let deckIDs: [String]
    var ownerID: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name
        case deckIDs = "decks"
        case ownerID = "userId"
    }

    var isEditable: Bool { ownerID != nil }
}

nonisolated struct CardsDeck: Decodable, Hashable, Identifiable {
    let id: String
    let name: String
    let section: String?
    let cardCount: Int?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name
        case section
        case cardCount
    }

    var studyPath: String { "/study/\(id)" }
}

nonisolated struct CardsDeckSection: Identifiable {
    let title: String
    var decks: [CardsDeck]

    var id: String { title }

    static func grouping(_ decks: [CardsDeck], orderedBy deckIDs: [String]) -> [CardsDeckSection] {
        let position = Dictionary(deckIDs.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = decks.sorted { position[$0.id] ?? .max < position[$1.id] ?? .max }
        return ordered.reduce(into: []) { sections, deck in
            let title = deck.section ?? ""
            if let index = sections.firstIndex(where: { $0.title == title }) {
                sections[index].decks.append(deck)
            } else {
                sections.append(CardsDeckSection(title: title, decks: [deck]))
            }
        }
    }
}
