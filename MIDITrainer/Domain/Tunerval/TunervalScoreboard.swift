import Foundation

/// Tunerval's ladder: the interval's question offset shrinks by 3.5% per net correct answer.
nonisolated enum TunervalDifficulty {
    static let maximumCents = 100.0
    private static let factor = 0.965

    static func cents(netCorrect: Int) -> Double {
        maximumCents * pow(factor, Double(max(0, netCorrect)))
    }
}

nonisolated struct TunervalOutcome: Equatable, Sendable {
    let interval: Int
    let isCorrect: Bool
}

nonisolated struct TunervalIntervalScore: Equatable, Sendable {
    private(set) var netCorrect = 0
    private(set) var bestCents = TunervalDifficulty.maximumCents
    private(set) var answerCount = 0

    var cents: Double { TunervalDifficulty.cents(netCorrect: netCorrect) }

    mutating func record(isCorrect: Bool) {
        answerCount += 1
        netCorrect = isCorrect ? netCorrect + 1 : max(0, netCorrect - 1)
        if isCorrect { bestCents = min(bestCents, cents) }
    }
}

/// Every interval's score, rebuilt by replaying stored answers in order.
nonisolated struct TunervalScoreboard: Equatable, Sendable {
    private static let weakIntervalBias = 3.5
    private var scores: [Int: TunervalIntervalScore] = [:]

    init(outcomes: [TunervalOutcome] = []) {
        outcomes.forEach { record($0) }
    }

    subscript(interval: Int) -> TunervalIntervalScore {
        scores[interval] ?? TunervalIntervalScore()
    }

    var intervals: [Int] { scores.keys.sorted() }

    mutating func record(_ outcome: TunervalOutcome) {
        scores[outcome.interval, default: TunervalIntervalScore()].record(isCorrect: outcome.isCorrect)
    }

    /// Picks among `intervals`, weighting each by its difficulty to the 3.5 power.
    func pickInterval(from intervals: [Int], using rng: inout some RandomNumberGenerator) -> Int {
        let weights = intervals.map { pow(self[$0].cents, Self.weakIntervalBias) }
        var remaining = Double.random(in: 0..<weights.reduce(0, +), using: &rng)
        for (interval, weight) in zip(intervals, weights) {
            remaining -= weight
            if remaining < 0 { return interval }
        }
        return intervals[intervals.count - 1]
    }
}
