import Foundation

nonisolated struct CardsUserStats: Decodable {
    let currentStreak: Int
    let lastActivityDate: String?

    func streak(now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let lastActivityDate,
              let gap = PracticeDay.daysBetween(lastActivityDate, PracticeDay.identifier(for: now, calendar: calendar), calendar: calendar),
              gap <= 1 else { return 0 }
        return currentStreak
    }
}
