import Foundation

/// Something drawn with notes that takes their color: an accidental, a stem, a flag or a slice of a beam.
nonisolated struct LessonMark: Codable, Equatable, Sendable {
    let notes: [String]
    let page: Int
    let rect: LessonRect

    /// An accidental turns with the note it stands before, a stem or a flag once every note on the stem has,
    /// so a chord's stem says the whole chord was right, and a beam once every note it joins has.
    func turns(with green: Set<String>) -> Bool {
        !notes.isEmpty && green.isSuperset(of: notes)
    }
}

/// What is painted green on one page: the heads of the notes that counted, and the marks that turned with
/// them. A mark that has not turned keeps its own color, even where the green of a head beside it reaches.
nonisolated struct LessonGreen: Equatable, Sendable {
    var heads: [LessonRect] = []
    var marks: [LessonRect] = []
    var unturned: [LessonRect] = []
}

nonisolated extension LessonBundle {
    func green(of notes: Set<String>, onPage page: Int) -> LessonGreen {
        let marks = sections.flatMap { $0.marks ?? [] }.filter { $0.page == page }
        return LessonGreen(
            heads: sections.flatMap(\.notes).filter { $0.page == page && notes.contains($0.id) }.map(\.rect),
            marks: marks.filter { $0.turns(with: notes) }.map(\.rect),
            unturned: marks.filter { !$0.turns(with: notes) }.map(\.rect)
        )
    }
}
