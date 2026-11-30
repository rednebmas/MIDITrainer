import Foundation

/// Display math for the pitch graph, in cents from the target. The scale fits the target zone,
/// plus the Harmony root at its true distance: below the zone for "above", above it for "below".
nonisolated struct SingGraphGeometry: Equatable {
    static let plainSpanCents = 150.0
    static let rootPaddingCents = 75.0
    static let lineBreakCents = 100.0
    static let minimumRunFrames = 3

    let lowCents: Double
    let highCents: Double
    let rootCents: Double?

    init(prompt: SingPrompt?) {
        guard let harmony = prompt?.harmony else {
            rootCents = nil
            lowCents = -Self.plainSpanCents
            highCents = Self.plainSpanCents
            return
        }
        let distance = Double(harmony.interval.semitones) * 100
        let root = harmony.isAbove ? -distance : distance
        rootCents = root
        lowCents = min(-Self.plainSpanCents, root - Self.rootPaddingCents)
        highCents = max(Self.plainSpanCents, root + Self.rootPaddingCents)
    }

    /// The whole semitones around the target that fit on the graph.
    var neighborSemitones: [Int] {
        (Int((lowCents / 100).rounded(.up))...Int((highCents / 100).rounded(.down))).filter { $0 != 0 }
    }

    /// 0 at the top of the graph, 1 at the bottom.
    func fraction(cents: Double) -> Double {
        (highCents - cents) / (highCents - lowCents)
    }

    /// The sung line as runs of nearby voiced frames. A run breaks on an unvoiced frame or a jump
    /// over a semitone, and runs under three frames (onset glitches) aren't drawn.
    static func segments(_ frames: [PitchFrame], target: Int) -> [[(time: TimeInterval, cents: Double)]] {
        var runs: [[(time: TimeInterval, cents: Double)]] = []
        var current: [(time: TimeInterval, cents: Double)] = []
        for frame in frames {
            let cents = frame.midi.map { PitchMath.wrappedSemitones($0, from: Double(target)) * 100 }
            if let last = current.last, cents.map({ abs($0 - last.cents) > lineBreakCents }) ?? true {
                runs.append(current)
                current = []
            }
            if let cents { current.append((frame.time, cents)) }
        }
        runs.append(current)
        return runs.filter { $0.count >= minimumRunFrames }
    }

    /// One run per stretch of a MIDI note held on consecutive frames, at the note's exact pitch.
    static func keySegments(_ keys: [KeyFrame], target: Int) -> [[(time: TimeInterval, cents: Double)]] {
        let notes = keys.reduce(into: Set<Int>()) { $0.formUnion($1.notes) }
        return notes.sorted().flatMap { note in
            segments(keys.map { PitchFrame(time: $0.time, midi: $0.notes.contains(note) ? Double(note) : nil) }, target: target)
        }
    }
}
