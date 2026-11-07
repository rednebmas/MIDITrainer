import Foundation

/// One pitch reading on the tracker's fixed 10 ms grid. `midi` is nil when unvoiced.
nonisolated struct PitchFrame: Equatable, Sendable {
    let time: TimeInterval
    let midi: Double?
}

nonisolated enum PitchMath {
    static func midi(fromHz hz: Double) -> Double {
        69 + 12 * log2(hz / 440)
    }

    static func hz(fromMidi midi: Double) -> Double {
        440 * pow(2, (midi - 69) / 12)
    }

    /// Distance from `target` in semitones, wrapped to ±6 so a note sung in any octave counts.
    static func wrappedSemitones(_ midi: Double, from target: Double) -> Double {
        let shifted = (midi - target + 6).truncatingRemainder(dividingBy: 12)
        return (shifted < 0 ? shifted + 12 : shifted) - 6
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
