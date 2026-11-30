import Foundation

extension LearningMode {
    var scaleType: ScaleType {
        switch self {
        case .major: .major
        case .minor: .naturalMinor
        }
    }
}

/// Plays the excerpt a learning seed names: its notes at their real distance from the tonic of
/// the current key, with their real lengths, whether or not they are in the scale. A seed that
/// names nothing in the deck falls back to a random melody, as the bundled libraries do when no
/// phrase fits.
struct LearningMelodySource: MelodySource {
    let library: LearningLibrary
    let seed: UInt64

    func generateMelody(
        lengthRange: ClosedRange<Int>,
        scale: Scale,
        allowedDegrees: [ScaleDegree],
        allowedOctaves: [Int],
        rng: inout SeededGenerator
    ) -> MelodyGenerationResult {
        guard let excerpt = library.excerpt(for: seed) else {
            return RandomMelodySource().generateMelody(
                lengthRange: lengthRange,
                scale: scale,
                allowedDegrees: allowedDegrees,
                allowedOctaves: allowedOctaves,
                rng: &rng
            )
        }
        let song = excerpt.entry.song
        let tonic = LearningPlacement.tonic(for: song.semitoneRange, key: scale.key, allowedOctaves: allowedOctaves)
        return MelodyGenerationResult(
            notes: excerpt.notes.map { UInt8(clamping: min(tonic + $0.semitones, 127)) },
            sourceId: excerpt.sourceId,
            sourceTitle: excerpt.title,
            durations: excerpt.notes.map(\.beats),
            scaleType: song.mode.scaleType
        )
    }
}
