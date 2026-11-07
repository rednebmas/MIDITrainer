import Foundation

/// How one harmony interval has gone so far. Averages cover held notes only; nil when none.
nonisolated struct HarmonyIntervalStats: Identifiable, Equatable {
    let interval: HarmonyInterval
    let attempts: Int
    let skips: Int
    let averageMissCents: Double?
    let averageSecondsToHold: Double?

    var id: Int { interval.rawValue }
    var skipRate: Double { attempts == 0 ? 0 : Double(skips) / Double(attempts) }
}
