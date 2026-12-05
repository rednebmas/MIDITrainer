import Foundation

enum MIDINoteEvent: Equatable {
    case noteOn(noteNumber: UInt8, velocity: UInt8)
    case noteOff(noteNumber: UInt8)

    var noteNumber: UInt8 {
        switch self {
        case .noteOn(let noteNumber, _), .noteOff(let noteNumber): noteNumber
        }
    }
}
