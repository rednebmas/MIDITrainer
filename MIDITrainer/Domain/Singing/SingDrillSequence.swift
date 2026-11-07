import Foundation

/// Endless, seed-reproducible stream of prompts for a drill.
nonisolated struct SingDrillSequence {
    private let drill: SingDrill
    private let notes: [Int]
    private let scaleCycle: [Int]
    private let harmony: HarmonyPicker
    private var rng: any RandomNumberGenerator
    private var scaleIndex = 0
    private var previous: Int?

    init(
        drill: SingDrill, range: ClosedRange<Int>, scale: Scale,
        harmony: HarmonyOptions = HarmonyOptions(), rng: any RandomNumberGenerator
    ) {
        self.drill = drill
        self.rng = rng
        notes = Array(range)
        scaleCycle = Self.upAndDown(scale: scale, range: range)
        self.harmony = HarmonyPicker(options: harmony, range: range)
    }

    mutating func next() -> SingPrompt {
        let prompt: SingPrompt
        switch drill {
        case .random: prompt = SingPrompt(target: nextRandomNote())
        case .scale: prompt = SingPrompt(target: nextScaleNote())
        case .harmony: prompt = harmony.next(after: previous, using: &rng)
        }
        previous = prompt.target
        return prompt
    }

    private mutating func nextScaleNote() -> Int {
        guard !scaleCycle.isEmpty else { return nextRandomNote() }
        defer { scaleIndex = (scaleIndex + 1) % scaleCycle.count }
        return scaleCycle[scaleIndex]
    }

    private mutating func nextRandomNote() -> Int {
        let candidates = randomCandidates()
        return candidates[Int.random(in: candidates.indices, using: &rng)]
    }

    private func randomCandidates() -> [Int] {
        let different = notes.filter { $0 != previous }
        return different.isEmpty ? notes : different
    }

    private static func upAndDown(scale: Scale, range: ClosedRange<Int>) -> [Int] {
        let degrees = ScaleDegree.allCases.filter { $0 != .viii }
        let ascending = (-1...9)
            .flatMap { octave in degrees.compactMap { scale.midiNoteNumber(for: $0, octave: octave).map(Int.init) } }
            .filter(range.contains)
            .sorted()
        return ascending + ascending.dropFirst().dropLast().reversed()
    }
}
