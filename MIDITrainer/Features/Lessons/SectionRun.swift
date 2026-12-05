import Foundation

extension SectionPlayer {
    /// The notes of a run that shows his timing, and his timing on them.
    struct TimedNotes: Equatable {
        let section: LessonSection
        let notes: [LessonNote]
        var timing = SectionTiming()
    }

    /// One press of play: the section, how it is being played, and the pass he is on.
    struct Run: Equatable {
        let section: LessonSection
        var tempo: Int
        let clickOn: Bool
        let selection: BarSelection?
        /// How many beats are covered, as he has it set; nil in a section that does not have him read ahead.
        var beatsCovered: Int? = nil
        /// Whether the keyboard plays the notes of the run for him to hear and play along with.
        var playAlong = false
        /// Whether his timing on each note is drawn under it.
        var showsTiming = false
        var pass = 1

        /// What is being played: the bars on repeat, or the whole section.
        var bars: [LessonBar] { selection?.bars(of: section) ?? section.bars }
        var notes: [LessonNote] { selection?.notes(of: section) ?? section.notes }
        var columns: [LessonColumn] { selection?.columns(of: section) ?? section.columns ?? [] }

        /// The beats to cover when the music is on `beat`: none until he has come in, and none where he covers none.
        func covered(atBeat beat: Double?) -> [LessonColumn] {
            guard let beat, let beatsCovered else { return [] }
            return columns.covered(atBeat: beat, count: beatsCovered)
        }
    }
}
