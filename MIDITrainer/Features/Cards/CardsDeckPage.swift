import Foundation

enum CardsDeckPage: String, CaseIterable, Identifiable {
    case stats
    case list

    var id: Self { self }

    var title: String {
        switch self {
        case .stats: "Deck Stats"
        case .list: "All Cards"
        }
    }

    var systemImage: String {
        switch self {
        case .stats: "chart.line.uptrend.xyaxis"
        case .list: "list.bullet"
        }
    }

    func url(for deck: CardsDeck) -> URL {
        CardsServer.web.appending(path: "\(deck.studyPath)/\(rawValue)")
    }
}
