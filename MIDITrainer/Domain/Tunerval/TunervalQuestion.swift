import Foundation

/// One note to sound: a fractional MIDI pitch, its length, and its loudness (0–1).
nonisolated struct TunervalTone: Equatable, Sendable {
    let pitch: Double
    let seconds: Double
    let loudness: Double
}

nonisolated struct TunervalQuestion: Equatable, Sendable {
    let interval: Int
    let referenceMidi: Int
    let answer: TunervalAnswer
    let offsetCents: Double
    let reference: TunervalTone
    let question: TunervalTone

    /// The question note as it would sound if `answer` were right, for comparing after a miss.
    func tone(for answer: TunervalAnswer) -> TunervalTone {
        TunervalTone(pitch: pitch(for: answer), seconds: question.seconds, loudness: question.loudness)
    }

    func pitch(for answer: TunervalAnswer) -> Double {
        Self.pitch(referenceMidi: referenceMidi, interval: interval, answer: answer, offsetCents: offsetCents)
    }

    static func pitch(referenceMidi: Int, interval: Int, answer: TunervalAnswer, offsetCents: Double) -> Double {
        Double(referenceMidi + interval) + answer.centsSign * offsetCents / 100
    }
}
