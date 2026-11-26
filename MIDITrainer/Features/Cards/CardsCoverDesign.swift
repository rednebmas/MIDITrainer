import SwiftUI

struct CardsCoverPalette {
    let paper: Color
    let ink: Color
    let accent: Color
    let pop: Color
    let mark: Color

    static let all: [CardsCoverPalette] = [
        CardsCoverPalette(paper: "F2B8C3", ink: "1F2A26", accent: "E58FA0", pop: "F4F6F1", mark: "E58FA0"),
        CardsCoverPalette(paper: "24406E", ink: "F4F6F1", accent: "8FB4E5", pop: "F2B8C3", mark: "24406E"),
        CardsCoverPalette(paper: "F1EBDD", ink: "1F2A26", accent: "E0B04A", pop: "E58FA0", mark: "E0B04A"),
        CardsCoverPalette(paper: "E0B04A", ink: "1F2A26", accent: "F4F6F1", pop: "2F5D50", mark: "E0B04A"),
        CardsCoverPalette(paper: "A9C7B5", ink: "1F2A26", accent: "2F5D50", pop: "F4F6F1", mark: "2F5D50"),
        CardsCoverPalette(paper: "1F2A26", ink: "F4F6F1", accent: "F2B8C3", pop: "A9C7B5", mark: "E58FA0"),
        CardsCoverPalette(paper: "FFFFFF", ink: "1F2A26", accent: "E58FA0", pop: "E0B04A", mark: "E58FA0"),
        CardsCoverPalette(paper: "2F5D50", ink: "F4F6F1", accent: "F2B8C3", pop: "A9C7B5", mark: "2F5D50"),
    ]

    private init(paper: String, ink: String, accent: String, pop: String, mark: String) {
        (self.paper, self.ink, self.accent, self.pop, self.mark) = (
            Color(hex: paper), Color(hex: ink), Color(hex: accent), Color(hex: pop), Color(hex: mark)
        )
    }
}

nonisolated enum CardsCoverMotif: Equatable {
    case staff
    case keys
    case blocks
    case interval
    case typography

    private static let keywords: [(CardsCoverMotif, [String])] = [
        (.interval, ["interval", "tritone", "sub"]),
        (.blocks, ["blues", "bar", "progression"]),
        (.keys, ["voicing", "chord", "keyboard", "scale", "triad"]),
        (.staff, ["clef", "ledger", "line", "space", "note", "sheet", "read"]),
    ]

    init(deck: CardsDeck) {
        self = Self.matching(deck.name) ?? deck.section.flatMap(Self.matching) ?? .typography
    }

    private static func matching(_ text: String) -> CardsCoverMotif? {
        let words = text.lowercased().split { !$0.isLetter }
        return keywords.first { _, prefixes in
            words.contains { word in prefixes.contains { word.hasPrefix($0) } }
        }?.0
    }
}

struct CardsCoverDesign {
    static let canvas: CGFloat = 160

    let title: String
    let motif: CardsCoverMotif
    let palette: CardsCoverPalette
    let seed: UInt64

    init(deck: CardsDeck) {
        title = deck.name
        motif = CardsCoverMotif(deck: deck)
        seed = deck.id.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        palette = CardsCoverPalette.all[Int(seed % UInt64(CardsCoverPalette.all.count))]
    }

    func variation(_ salt: UInt64, below limit: Int) -> Int {
        Int((seed >> (salt * 8)) % UInt64(limit))
    }
}
