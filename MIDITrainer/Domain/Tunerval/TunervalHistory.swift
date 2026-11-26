import Foundation

/// One stored Tunerval answer, as the history chart reads it.
nonisolated struct TunervalHistoryEntry: Equatable, Identifiable, Sendable {
    let id: Int64
    let at: Date
    let interval: Int
    let difficultyCents: Double
    let correctAnswer: TunervalAnswer
    let givenAnswer: TunervalAnswer
    let secondsToAnswer: Double
    let listensAfterMiss: Int

    var isCorrect: Bool { correctAnswer == givenAnswer }
    var outcome: TunervalOutcome { TunervalOutcome(interval: interval, isCorrect: isCorrect) }
}

nonisolated struct TunervalHistoryPoint: Equatable, Identifiable, Sendable {
    let index: Int
    let cents: Double
    let entry: TunervalHistoryEntry

    var id: Int { index }
}

nonisolated enum TunervalHistory {
    /// One interval's difficulty per answer, or (for nil) the original's all-interval running average:
    /// each interval starts at its first difficulty in `entries`, and each answer updates its interval.
    static func series(_ entries: [TunervalHistoryEntry], interval: Int?) -> [TunervalHistoryPoint] {
        guard let interval else { return runningAverage(entries) }
        return entries.filter { $0.interval == interval }.enumerated().map { index, entry in
            TunervalHistoryPoint(index: index, cents: entry.difficultyCents, entry: entry)
        }
    }

    private static func runningAverage(_ entries: [TunervalHistoryEntry]) -> [TunervalHistoryPoint] {
        var latest: [Int: Double] = [:]
        for entry in entries where latest[entry.interval] == nil {
            latest[entry.interval] = entry.difficultyCents
        }
        return entries.enumerated().map { index, entry in
            latest[entry.interval] = entry.difficultyCents
            let average = latest.values.reduce(0, +) / Double(latest.count)
            return TunervalHistoryPoint(index: index, cents: average, entry: entry)
        }
    }
}

nonisolated enum TunervalHistoryRange: String, CaseIterable, Identifiable, Sendable {
    case today = "Today"
    case week = "Week"
    case month = "Month"
    case all = "All"

    var id: String { rawValue }

    func start(now: Date = Date()) -> Date {
        switch self {
        case .today: return PracticeDay.startOfCurrentPracticeDay(now: now)
        case .week: return now.addingTimeInterval(-7 * 86_400)
        case .month: return now.addingTimeInterval(-31 * 86_400)
        case .all: return .distantPast
        }
    }
}
