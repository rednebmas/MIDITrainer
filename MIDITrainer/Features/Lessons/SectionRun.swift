import Foundation

extension SectionPlayer {
    /// One press of play: the section, how it is being played, and the pass he is on.
    struct Run: Equatable {
        let section: LessonSection
        let tempo: Int
        let clickOn: Bool
        let selection: BarSelection?
        var pass = 1

        /// What is being played: the bars on repeat, or the whole section.
        var bars: [LessonBar] { selection?.bars(of: section) ?? section.bars }
        var notes: [LessonNote] { selection?.notes(of: section) ?? section.notes }
        var columns: [LessonColumn] { selection?.columns(of: section) ?? section.columns ?? [] }

        /// The beats to cover when the music is on `beat`: none unless the section hides beats and he has come in.
        func covered(atBeat beat: Double?) -> [LessonColumn] {
            guard let beat, let count = section.hide else { return [] }
            return columns.covered(atBeat: beat, count: count)
        }
    }
}
