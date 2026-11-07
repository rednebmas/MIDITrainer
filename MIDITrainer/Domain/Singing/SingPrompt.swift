import Foundation

/// One note to sing. In the Harmony drill the piano sounds a root and the singer finds the
/// target an interval away; otherwise the piano sounds the target itself.
nonisolated struct SingPrompt: Equatable, Sendable {
    let target: Int
    let harmony: HarmonyStep?

    init(target: Int, harmony: HarmonyStep? = nil) {
        self.target = target
        self.harmony = harmony
    }

    var reference: Int { harmony?.root ?? target }
}

nonisolated struct HarmonyStep: Equatable, Sendable {
    let interval: HarmonyInterval
    let isAbove: Bool

    /// The target sits `interval` above the root when `isAbove`, so the root is below it.
    let root: Int

    init(target: Int, interval: HarmonyInterval, isAbove: Bool) {
        self.interval = interval
        self.isAbove = isAbove
        root = isAbove ? target - interval.semitones : target + interval.semitones
    }

    var directionWord: String { isAbove ? "above" : "below" }
    var instruction: String { "Sing a \(interval.name) \(directionWord)" }
}
