import Foundation

/// Sounds Tunerval's notes: a sine on the iPad, or a synth over MIDI.
protocol TunervalTonePlayer: AnyObject {
    func play(_ tone: TunervalTone)
    /// Stops any sounding note and leaves the instrument in tune.
    func silence()
}

nonisolated enum TunervalPhrase: Hashable, Sendable {
    case interval(Int)
    case incorrect

    var resourceName: String {
        switch self {
        case .incorrect: return "tunerval-incorrect"
        case .interval(0): return "tunerval-unison"
        case .interval(let semitones): return "tunerval-\(semitones > 0 ? "up" : "down")-\(abs(semitones))"
        }
    }
}

protocol TunervalSpeaker: AnyObject {
    /// Starts speaking and returns the clip's length in seconds.
    @discardableResult func say(_ phrase: TunervalPhrase) -> TimeInterval
}
