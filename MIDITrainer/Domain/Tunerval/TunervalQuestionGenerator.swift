import Foundation

/// Seeded Tunerval questions: a weighted interval, a reference in range, and masked length and loudness.
nonisolated struct TunervalQuestionGenerator {
    private static let shortestNote = 0.1
    private static let quietestLoudness = 0.6

    private var rng: SeededGenerator

    init(seed: UInt64) {
        rng = SeededGenerator(seed: seed)
    }

    mutating func next(settings: TunervalSettings, scoreboard: TunervalScoreboard) -> TunervalQuestion {
        let interval = scoreboard.pickInterval(from: settings.sortedIntervals, using: &rng)
        let referenceMidi = Int.random(in: settings.noteRange, using: &rng)
        let answer = TunervalAnswer.allCases.randomElement(using: &rng) ?? .inTune
        let offsetCents = scoreboard[interval].cents
        let quietensReference = Bool.random(using: &rng)
        let reference = tone(pitch: Double(referenceMidi), settings: settings, quieter: quietensReference)
        let pitch = TunervalQuestion.pitch(referenceMidi: referenceMidi, interval: interval, answer: answer, offsetCents: offsetCents)
        let question = tone(pitch: pitch, settings: settings, quieter: !quietensReference)
        return TunervalQuestion(
            interval: interval, referenceMidi: referenceMidi, answer: answer,
            offsetCents: offsetCents, reference: reference, question: question
        )
    }

    private mutating func tone(pitch: Double, settings: TunervalSettings, quieter: Bool) -> TunervalTone {
        let variation = settings.noteVariationSeconds
        let seconds = settings.noteSeconds + Double.random(in: 0...1, using: &rng) * variation - variation / 2
        let loudness = quieter ? Double.random(in: Self.quietestLoudness...1, using: &rng) : 1
        return TunervalTone(pitch: pitch, seconds: max(seconds, Self.shortestNote), loudness: loudness)
    }
}
