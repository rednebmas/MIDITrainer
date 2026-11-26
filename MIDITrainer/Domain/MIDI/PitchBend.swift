import Foundation

nonisolated enum PitchBend {
    static let center: UInt16 = 8192
    private static let maximum: UInt16 = 16383

    struct Split: Equatable {
        let note: UInt8
        let bend: UInt16
    }

    /// The nearest key to a fractional MIDI pitch, and the 14-bit bend that reaches the pitch from it.
    static func split(pitch: Double, rangeSemitones: Int) -> Split {
        let nearest = min(max(pitch.rounded(), 0), 127)
        let steps = (pitch - nearest) / Double(max(rangeSemitones, 1)) * Double(center)
        let bend = min(max(Double(center) + steps.rounded(), 0), Double(maximum))
        return Split(note: UInt8(nearest), bend: UInt16(bend))
    }
}
