import Foundation

/// Something he can press play on: an engraved piece of music, or a step checked by a verifier of its own.
nonisolated struct LessonSection: Codable, Equatable, Identifiable, Sendable {
    struct Requirement: Codable, Equatable, Sendable {
        let cleanPasses: Int
        let share: Double
    }

    struct VerifierChoice: Codable, Equatable, Sendable {
        let id: String
        let script: String?
        let params: JSONValue
    }

    static let defaultWindow = 0.1
    /// The tempos a section can be played at.
    static let tempos = 30...240

    let id: String
    let name: String
    let step: Int?
    let tempo: Int
    let requirement: Requirement
    let verifier: VerifierChoice
    let beatsPerBar: Double
    /// Seconds either side of a beat that still count as on it, when the lesson sets its own.
    let window: Double?
    let anchor: LessonAnchor
    let bars: [LessonBar]
    let notes: [LessonNote]

    var beats: Double {
        bars.last.map { $0.beat + $0.beats } ?? 0
    }

    var timingWindow: Double { window ?? Self.defaultWindow }

    var pages: [Int] {
        Array(Set(bars.map(\.page))).sorted()
    }

    func bar(numbered number: Int) -> LessonBar? {
        bars.first { $0.number == number }
    }

    /// The bar the music is in at `beat`, counted from the start of the section.
    func bar(atBeat beat: Double) -> LessonBar? {
        bars.last { $0.beat <= beat } ?? bars.first
    }
}

nonisolated struct LessonBar: Codable, Equatable, Sendable {
    let number: Int
    let beat: Double
    let beats: Double
    let page: Int
    let rect: LessonRect

    var endBeat: Double { beat + beats }
}

nonisolated struct LessonNote: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let midi: Int
    let bar: Int
    let beat: Double
    let beats: Double
    let grace: Bool
    let tied: Bool
    let staff: Int
    let played: Bool
    let page: Int
    let rect: LessonRect

    /// A note he has to strike: his own to play, and not the continuation of a tie.
    var isTarget: Bool { played && !tied }
}
