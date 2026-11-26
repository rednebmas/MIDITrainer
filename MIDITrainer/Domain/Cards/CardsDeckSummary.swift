import Foundation

nonisolated struct CardsDeckSummary: Equatable {
    let cardCount: Int
    let newCards: Int
    let lastPlayed: Date?
    let playedToday: Bool
    let secondsPerCard: Double?
    let secondsFasterThisWeek: Double?

    init(_ stats: CardsDeckStats, now: Date = Date(), calendar: Calendar = .current) {
        let median = stats.stats?.medianTimeTaken.flatMap { $0 > 0 ? $0 : nil }
        let lastPlayed = stats.statsByCardId.values.map(\.lastAttemptedAt).max()
        cardCount = stats.numCards
        newCards = Self.unplayedCount(in: stats)
        self.lastPlayed = lastPlayed
        playedToday = lastPlayed.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        secondsPerCard = median
        secondsFasterThisWeek = median.flatMap {
            Self.speedup(to: $0, since: stats.stats?.medianHistory ?? [], now: now, calendar: calendar)
        }
    }

    private static func unplayedCount(in stats: CardsDeckStats) -> Int {
        let seen = Set(stats.statsByCardId.keys).union(stats.stats?.hiddenCardIds ?? [])
        return max(stats.numCards - seen.count, 0)
    }

    private static func speedup(
        to median: Double,
        since history: [CardsDeckStats.MedianPoint],
        now: Date,
        calendar: Calendar
    ) -> Double? {
        guard let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
              let baseline = history.filter({ $0.date <= weekAgo }).max(by: { $0.date < $1.date }) else { return nil }
        let faster = ((baseline.median - median) * 10).rounded() / 10
        return faster > 0 ? faster : nil
    }
}
