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

    /// The finished note. `grade` and `secondsToHold` are nil when it was skipped.
    struct LastResult: Equatable {
        let targetMidi: Int
        let grade: SungNoteGrade?
        let secondsToHold: TimeInterval?
    }

    /// What the live meters show while listening.
    struct LiveReading: Equatable {
        static let none = LiveReading(wobbleCents: nil, holdProgress: 0, smoothedCents: nil)

        let wobbleCents: Double?
        let holdProgress: Double
        let smoothedCents: Double?
    }
}
