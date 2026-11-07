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

    struct LastResult: Equatable {
        let targetMidi: Int
        let grade: SungNoteGrade
    }
}
