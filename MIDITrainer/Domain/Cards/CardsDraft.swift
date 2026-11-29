import Foundation

nonisolated enum CardsCardType: String, Codable, CaseIterable, Identifiable {
    case chordMemory = "Chord Memory"
    case sheetMusic = "Sheet Music"
    case textPrompt = "Text Prompt"

    var id: Self { self }

    var title: String {
        switch self {
        case .chordMemory: "Chord progressions"
        case .sheetMusic: "Sheet music"
        case .textPrompt: "Notes from a text prompt"
        }
    }
}

nonisolated struct CardsDraftCard: Codable, Hashable {
    let json: JSONValue

    init(from decoder: Decoder) throws {
        json = try JSONValue(from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        try json.encode(to: encoder)
    }

    var type: CardsCardType { json["type"]?.text.flatMap(CardsCardType.init) ?? .sheetMusic }
    var chords: [String] { json["chords"]?.texts ?? [] }
    var key: String? { json["key"]?.text ?? json["question"]?["key"]?.text }

    var problems: [String] {
        (json["invalidChords"]?.texts ?? []).map { "Unknown chord \($0)" } + (json["problems"]?.texts ?? [])
    }

    var title: String { heading.title }
    var section: String? { heading.section }

    private var heading: (section: String?, title: String) {
        let prompt = json["prompt"]?.text ?? ""
        guard prompt.hasPrefix("["), let close = prompt.firstIndex(of: "]") else { return (nil, prompt) }
        let section = String(prompt[prompt.index(after: prompt.startIndex)..<close])
        let title = prompt[prompt.index(after: close)...].trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? (nil, section) : (section, title)
    }
}

nonisolated struct CardsDraft: Decodable, Hashable {
    let title: String
    let artist: String
    let key: String
    let cards: [CardsDraftCard]

    var usableCards: Set<Int> {
        Set(cards.indices.filter { cards[$0].problems.isEmpty })
    }
}

nonisolated struct CardsDraftJob: Decodable {
    enum Stage: String, Decodable {
        case uploading
        case generating
        case building
    }

    let stage: Stage
    let song: CardsDraft?
}

nonisolated struct CardsDraftRequest: Encodable, Equatable {
    static let photoOnlyText = "Make cards from this photo."

    var text: String
    var cardTypes: [CardsCardType]
    var splitLongSections: Bool
    var romanVariants: Bool
    var image: String?

    init(messages: [String], options: CardsDraftOptions, image: String?) {
        let written = messages.joined(separator: "\n\n")
        text = written.isEmpty ? Self.photoOnlyText : written
        cardTypes = CardsCardType.allCases.filter(options.cardTypes.contains)
        splitLongSections = options.splitLongSections
        romanVariants = options.romanVariants
        self.image = image
    }
}

nonisolated struct CardsDraftOptions: Equatable {
    var cardTypes: Set<CardsCardType> = [.chordMemory]
    var splitLongSections = true
    var romanVariants = false

    mutating func toggle(_ type: CardsCardType) {
        if cardTypes.contains(type), cardTypes.count > 1 {
            cardTypes.remove(type)
        } else {
            cardTypes.insert(type)
        }
    }
}
