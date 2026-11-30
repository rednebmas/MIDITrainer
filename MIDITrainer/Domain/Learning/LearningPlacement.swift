import Foundation

/// Where a song sits on the keyboard. Every phrase of a song is measured from the same tonic,
/// so excerpts, whole phrases and neighbouring phrases keep their real distance from each other.
nonisolated enum LearningPlacement {
    private static let tonicOctaves = 0...8

    /// The MIDI note of the tonic in `key` that keeps the song's lowest and highest notes
    /// (`semitones`, measured from the tonic) inside the allowed octaves, as near their middle
    /// as it can. A song wider than the allowed octaves spills over evenly instead of folding.
    static func tonic(for semitones: ClosedRange<Int>, key: Key, allowedOctaves: [Int]) -> Int {
        let octaves = allowedOctaves.isEmpty ? [4] : allowedOctaves
        let lowest = tonic(in: key, octave: octaves.min() ?? 4)
        let highest = tonic(in: key, octave: octaves.max() ?? 4) + 11
        func cost(_ tonic: Int) -> (Int, Int) {
            let low = tonic + semitones.lowerBound
            let high = tonic + semitones.upperBound
            return (max(lowest - low, 0) + max(high - highest, 0), abs(low + high - lowest - highest))
        }
        let candidates = tonicOctaves.map { tonic(in: key, octave: $0) }
        return candidates.min { cost($0) < cost($1) } ?? tonic(in: key, octave: 4)
    }

    private static func tonic(in key: Key, octave: Int) -> Int {
        (octave + 1) * 12 + key.root.rawValue
    }
}
