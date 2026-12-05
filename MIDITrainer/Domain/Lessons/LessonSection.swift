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
    /// A staff is four spaces tall, and a note head a little taller than one of them.
    private static let noteHeadsInAStaff = 3.76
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
    private(set) var notes: [LessonNote]
    /// What is drawn with the notes and takes their color. A bundle written before they were marked has none.
    private(set) var marks: [LessonMark]?
    /// Where each beat sits on the page. A bundle written before beats could be covered has none.
    private(set) var columns: [LessonColumn]?
    /// How many beats are covered while he plays, counting from the one the music is on, when the lesson
    /// has him read ahead. It is where the number starts: he changes it himself (`LessonBook.covered`).
    let hide: Int?
    /// The voicings he can pick between, the one the page shows first. Nil when the music has one.
    let voicings: [LessonVoicing]?
    /// The rows under the music where his timing on each note is drawn. None where the page has no room.
    let ticks: [LessonTickRow]?
    /// Whether the lesson shows his timing from the start, as for an exercise about when a note lands. He
    /// switches it himself (`LessonBook.timing`).
    let timing: Bool?
    /// The voicing after the first that this copy of the section shows, with its notes, marks and beats.
    private(set) var shownVoicing: LessonVoicing? = nil

    private enum CodingKeys: String, CodingKey {
        case id, name, step, tempo, requirement, verifier, beatsPerBar, window, anchor, bars, notes, marks, columns, hide, voicings
        case ticks, timing
    }

    /// The section as it is with the voicing named `name`: the page's own for the first, or for a name it lacks.
    func voiced(_ name: String?) -> LessonSection {
        guard let voicing = voicings?.dropFirst().first(where: { $0.name == name }) else { return self }
        var voiced = self
        voiced.notes = voicing.notes ?? notes
        voiced.marks = voicing.marks ?? marks
        voiced.columns = voicing.columns ?? columns
        voiced.shownVoicing = voicing
        return voiced
    }

    var beats: Double {
        bars.last.map { $0.beat + $0.beats } ?? 0
    }

    var timingWindow: Double { window ?? Self.defaultWindow }

    /// How tall one staff of this music is, as a share of the page. A bar's rect covers every staff of its
    /// line, so one staff is measured from the note heads.
    var staffHeight: Double {
        let head = notes.filter { !$0.grace }.map(\.rect.height).max()
        return head.map { $0 * Self.noteHeadsInAStaff } ?? bars.first?.rect.height ?? 0
    }

    /// How wide a note head of this music is, as a share of the page's width.
    var noteHeadWidth: Double {
        notes.filter { !$0.grace }.map(\.rect.width).min() ?? 0
    }

    /// The smallest space between one line of this music and the next on a page, or nil when it has one line.
    var lineGap: Double? {
        Dictionary(grouping: bars, by: \.page).values.flatMap { bars in
            let lines = Dictionary(grouping: bars.map(\.rect), by: \.y).values.compactMap(\.first).sorted { $0.y < $1.y }
            return zip(lines, lines.dropFirst()).map { $1.y - $0.maxY }
        }.min()
    }

    var pages: [Int] {
        Array(Set(bars.map(\.page))).sorted()
    }

    func bar(numbered number: Int) -> LessonBar? {
        bars.first { $0.number == number }
    }

    /// Whether `bar` is the first on its line of music, where the clef stands.
    func opensItsLine(_ bar: LessonBar) -> Bool {
        !bars.contains { $0.page == bar.page && $0.rect.y == bar.rect.y && $0.rect.x < bar.rect.x }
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

    /// A grace note is struck this many beats before the beat it leads into, when the app plays it.
    static let graceLeadBeats = 0.15

    /// A note he has to strike: his own to play, and not the continuation of a tie.
    var isTarget: Bool { played && !tied }
    /// The beat the app strikes it on: its own, or just ahead of it for a grace note.
    var strikeBeat: Double { beat - (grace ? Self.graceLeadBeats : 0) }
}
