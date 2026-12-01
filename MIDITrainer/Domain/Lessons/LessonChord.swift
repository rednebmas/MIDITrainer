import Foundation

/// A major or minor chord, whatever the octave.
nonisolated struct LessonChord: Equatable, Sendable {
    enum Quality: String, CaseIterable, Sendable {
        case major
        case minor

        /// Semitones from the root up to the third.
        var third: Int { self == .major ? 4 : 3 }
    }

    /// The root's place in the octave: 0 for C, up to 11 for B.
    let root: Int
    let quality: Quality

    /// The root, the third and the fifth, each by its place in the octave.
    var notes: [Int] { [root, (root + quality.third) % 12, (root + 7) % 12] }
}

nonisolated extension LessonChord {
    /// The chord these written notes dwell on. The lesson does not say what key its music is in, so this
    /// reads it from the notes: of the major and minor chords whose three notes are all written among them,
    /// the one whose notes last longest in all. A chord found this way is made only of notes he is playing.
    /// Between equals it is the one built on the lowest of the first notes, then a major one. Nil when no
    /// such chord is written whole.
    init?(dwelledOnIn notes: [LessonNote]) {
        var beats = Array(repeating: 0.0, count: 12)
        for note in notes { beats[note.midi % 12] += note.beats }
        let written = Set(notes.map { $0.midi % 12 })
        let bass = notes.min { ($0.beat, $0.midi) < ($1.beat, $1.midi) }.map { $0.midi % 12 }
        let rank = { (chord: LessonChord) in
            (Int((chord.notes.map { beats[$0] }.reduce(0, +) * 1000).rounded()), chord.root == bass ? 1 : 0,
             chord.quality == .major ? 1 : 0, -chord.root)
        }
        let whole = (0..<12).flatMap { root in Quality.allCases.map { LessonChord(root: root, quality: $0) } }
            .filter { $0.notes.allSatisfy(written.contains) }
        guard let chord = whole.max(by: { rank($0) < rank($1) }) else { return nil }
        self = chord
    }
}
