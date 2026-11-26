import Foundation

enum CardsCaption {
    static func shelf(_ deck: CardsDeck, _ summary: CardsDeckSummary?) -> String {
        joined(cards(deck, summary), shelfPace(summary))
    }

    static func course(_ turntable: CardsTurntable) -> String {
        joined(turntable.course.name, cards(turntable.deck, turntable.summary))
    }

    static func pace(_ summary: CardsDeckSummary?) -> String? {
        let pace = joined(
            summary?.secondsPerCard.map { "\(seconds($0)) a card" },
            summary?.secondsFasterThisWeek.map { "\(seconds($0)) faster this week" }
        )
        return pace.isEmpty ? nil : pace
    }

    static func spoken(_ deck: CardsDeck, _ summary: CardsDeckSummary?) -> String {
        let newCards = summary.flatMap { $0.newCards > 0 ? "\($0.newCards) new" : nil }
        return joined(deck.name, newCards, summary?.playedToday == true ? "played today" : nil, separator: ", ")
    }

    private static func shelfPace(_ summary: CardsDeckSummary?) -> String? {
        guard let summary else { return nil }
        guard summary.lastPlayed != nil else { return "not played" }
        return summary.secondsPerCard.map { "\(seconds($0)) each" }
    }

    private static func cards(_ deck: CardsDeck, _ summary: CardsDeckSummary?) -> String? {
        (summary?.cardCount ?? deck.cardCount).map { $0 == 1 ? "1 card" : "\($0) cards" }
    }

    private static func seconds(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)))) s"
    }

    private static func joined(_ parts: String?..., separator: String = " · ") -> String {
        parts.compactMap { $0 }.joined(separator: separator)
    }
}
