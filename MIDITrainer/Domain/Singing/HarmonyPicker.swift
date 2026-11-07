import Foundation

/// Picks harmony prompts: the target always lies in the singer's range, and the root is
/// derived from it and must be a sampled piano note. Any target in the sampled range has a
/// usable root on at least one side for intervals up to an octave, so a direction that
/// can't fit falls back to the other.
nonisolated struct HarmonyPicker {
    let options: HarmonyOptions
    let range: ClosedRange<Int>

    func next(after previousTarget: Int?, using rng: inout any RandomNumberGenerator) -> SingPrompt {
        let intervals = options.interval.intervals
        let interval = intervals[Int.random(in: intervals.indices, using: &rng)]
        let preferAbove = options.direction == .both ? Bool.random(using: &rng) : options.direction == .above
        for isAbove in [preferAbove, !preferAbove] {
            let candidates = targets(interval: interval, isAbove: isAbove, avoiding: previousTarget)
            guard !candidates.isEmpty else { continue }
            let target = candidates[Int.random(in: candidates.indices, using: &rng)]
            return SingPrompt(target: target, harmony: HarmonyStep(target: target, interval: interval, isAbove: isAbove))
        }
        let target = range.lowerBound
        return SingPrompt(target: target, harmony: HarmonyStep(target: target, interval: interval, isAbove: preferAbove))
    }

    private func targets(interval: HarmonyInterval, isAbove: Bool, avoiding previous: Int?) -> [Int] {
        let fitting = range.filter {
            PianoSamples.notes.contains(HarmonyStep(target: $0, interval: interval, isAbove: isAbove).root)
        }
        let fresh = fitting.filter { $0 != previous }
        return fresh.isEmpty ? fitting : fresh
    }
}
