import Foundation

extension SingModel {
    enum Phase: Equatable {
        case idle
        case listenToPiano
        case silence
        case sing
        case result
    }

    enum Notice: Equatable {
        case microphoneDenied
        case noVoiceHeard
        case audioFailed
    }

    /// The finished note.
    struct LastResult: Equatable {
        let prompt: SingPrompt
        let outcome: SingAttemptOutcome

        var grade: SungNoteGrade? {
            guard case .held(let grade, _) = outcome else { return nil }
            return grade
        }

        var secondsToHold: TimeInterval? {
            guard case .held(_, let seconds) = outcome else { return nil }
            return seconds
        }
    }

    /// What the live meters show while listening.
    struct LiveReading: Equatable {
        static let none = LiveReading(wobbleCents: nil, holdProgress: 0, smoothedCents: nil, keysDown: false, focusedHolds: 0)

        let wobbleCents: Double?
        let holdProgress: Double
        let smoothedCents: Double?
        /// A MIDI keyboard is sounding (or just released), so nothing is graded.
        let keysDown: Bool
        let focusedHolds: Int
    }
}
