import Foundation

/// Endless, seed-reproducible stream of target notes for a drill.
nonisolated struct SingDrillSequence {
    private static let jumpSemitones = 3...12

    private let drill: SingDrill
    private let notes: [Int]
    private let scaleCycle: [Int]
    private var rng: any RandomNumberGenerator
    private var scaleIndex = 0
    private var previous: Int?

    init(drill: SingDrill, range: ClosedRange<Int>, scale: Scale, rng: any RandomNumberGenerator) {
        self.drill = drill
        self.rng = rng
        notes = Array(range)
        scaleCycle = Self.upAndDown(scale: scale, range: range)
    }

    mutating func next() -> Int {
        let note = drill == .scale ? nextScaleNote() : nextRandomNote()
        previous = note
        return note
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
        guard let previous else { return notes }
        let different = notes.filter { $0 != previous }
        guard drill == .jumps else { return different.isEmpty ? notes : different }
        let jumps = notes.filter { Self.jumpSemitones.contains(abs($0 - previous)) }
        if !jumps.isEmpty { return jumps }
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
