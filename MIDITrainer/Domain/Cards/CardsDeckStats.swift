import Foundation

nonisolated struct CardsDeckStats: Decodable {
    struct CardStats: Decodable {
        let lastAttemptedAt: Date
    }

    struct MedianPoint: Decodable {
        let median: Double
        let date: Date
    }

    struct UserStats: Decodable {
        var medianTimeTaken: Double?
        var medianHistory: [MedianPoint]?
        var hiddenCardIds: [String]?
    }

    let numCards: Int
    let statsByCardId: [String: CardStats]
    let stats: UserStats?
}
