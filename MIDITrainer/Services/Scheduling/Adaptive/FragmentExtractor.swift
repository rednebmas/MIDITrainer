import Foundation

/// A key-relative 2-note transition lifted from a failed melody.
struct ExtractedFragment: Equatable {
    let fromDegree: ScaleDegree
    let fromOctave: Int
    let toDegree: ScaleDegree
    let toOctave: Int
    let intervalSemitones: Int

    func identity(octaveMatters: Bool) -> FragmentIdentity {
        FragmentIdentity(
            fromDegree: fromDegree,
            toDegree: toDegree,
            intervalSemitones: intervalSemitones,
            fromOctave: octaveMatters ? fromOctave : nil
        )
    }
}

/// Turns a failed melody into drillable fragments: for each note missed on
/// the first guess (index ≥ 1), the transition from the previous note plus two
/// variations that keep the start note fixed and step the target one scale
/// degree up and down (in key), so the user hears the interval instead of
/// memorizing the answer note. Index-0 failures have no incoming interval and
/// yield nothing; unison transitions and variations are dropped.
struct FragmentExtractor {
    private let scoringService = ScoringService()
    private static let targetShifts = [0, 1, -1]

    func extract(notes: [UInt8], failedIndices: Set<Int>, scale: Scale) -> [ExtractedFragment] {
        failedIndices.sorted().flatMap { index -> [ExtractedFragment] in
            guard index >= 1, index < notes.count else { return [] }
            return fragments(from: notes[index - 1], to: notes[index], scale: scale)
        }
    }

    private func fragments(from: UInt8, to: UInt8, scale: Scale) -> [ExtractedFragment] {
        guard from != to,
              let start = degreePosition(of: from, in: scale),
              let target = degreePosition(of: to, in: scale) else { return [] }
        return Self.targetShifts.compactMap { shift in
            guard let shifted = target.degree.shifted(by: shift, octave: target.octave),
                  let toMidi = scale.midiNoteNumber(for: shifted.degree, octave: shifted.octave),
                  toMidi != from else { return nil }
            return ExtractedFragment(
                fromDegree: start.degree,
                fromOctave: start.octave,
                toDegree: shifted.degree,
                toOctave: shifted.octave,
                intervalSemitones: Int(toMidi) - Int(from)
            )
        }
    }

    private func degreePosition(of midi: UInt8, in scale: Scale) -> (degree: ScaleDegree, octave: Int)? {
        guard let degree = scoringService.scaleDegree(for: midi, in: scale),
              let offset = scale.semitoneOffset(for: degree) else { return nil }
        let octave = (Int(midi) - scale.key.root.rawValue - offset) / 12 - 1
        guard scale.midiNoteNumber(for: degree, octave: octave) == midi else { return nil }
        return (degree, octave)
    }
}
