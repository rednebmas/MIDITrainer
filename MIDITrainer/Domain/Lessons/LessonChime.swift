import Foundation

/// The chime for a streak of clean passes: one sound, a rising run up a chord. It is played on the chord the
/// music being played dwells on, in the octave of that music, so it belongs to what he is playing.
nonisolated struct LessonChime: Equatable, Sendable {
    /// The notes the run can start on: `scripts/lesson_chimes/generate.py` renders a clip for each. Lower, the
    /// run is lost under his own playing on this device's speaker; higher, it is shrill.
    static let roots = 60...83

    /// The MIDI note the run starts on.
    let root: Int
    let quality: LessonChord.Quality

    var resourceName: String { "lesson-chime-\(quality.rawValue)-\(root)" }
}

nonisolated extension LessonChime {
    /// The chime for `notes`, the part of `section` being played: on the chord those notes dwell on, or the
    /// whole section's when they spell out none, in the octave their middle note is in.
    init(playing notes: [LessonNote], of section: LessonSection) {
        let chord = LessonChord(dwelledOnIn: notes) ?? LessonChord(dwelledOnIn: section.notes) ?? LessonChord(root: 0, quality: .major)
        let pitches = notes.map(\.midi).sorted()
        let middle = pitches.isEmpty ? Self.roots.lowerBound : pitches[pitches.count / 2]
        let octave = min(max(middle / 12, Self.roots.lowerBound / 12), Self.roots.upperBound / 12)
        self.init(root: octave * 12 + chord.root, quality: chord.quality)
    }
}
