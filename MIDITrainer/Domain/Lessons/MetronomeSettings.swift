import Foundation

/// How the click behaves. Kept with every pass, so the coach knows exactly what he was playing against.
nonisolated struct MetronomeSettings: Codable, Equatable, Sendable {
    enum Sound: String, Codable, CaseIterable, Sendable {
        case midi
        case speaker
    }

    enum Test: String, Codable, CaseIterable, Sendable {
        case none
        case dropout
        case fading
        case countIn
    }

    static let beatCounts = 2...7

    var sound = Sound.midi
    var clicksPerBeat = 1
    var test = Test.none
    /// Which beats of the bar click, for each length of bar he has set up. A missing length clicks on every beat.
    var patterns: [Int: [Bool]] = [:]
    /// The tempo and bar length of the metronome when it runs by itself, with no section playing.
    var freeTempo = 80
    var freeBeats = 4

    func pattern(forBeats beats: Int) -> [Bool] {
        patterns[beats] ?? Array(repeating: true, count: beats)
    }

    func mutedBeats(forBeats beats: Int) -> [Int] {
        pattern(forBeats: beats).enumerated().filter { !$0.element }.map { $0.offset + 1 }
    }
}
