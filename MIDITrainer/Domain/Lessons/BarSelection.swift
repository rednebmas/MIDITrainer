import Foundation

/// Bars of one section picked out to repeat. Whole bars only.
nonisolated struct BarSelection: Equatable, Sendable {
    let sectionId: String
    let from: Int
    let to: Int

    init(sectionId: String, from: Int, to: Int) {
        self.sectionId = sectionId
        self.from = min(from, to)
        self.to = max(from, to)
    }

    var label: String {
        from == to ? "bar \(from)" : "bars \(from) to \(to)"
    }

    var repeatLabel: String { "\(label) on repeat" }

    func bars(of section: LessonSection) -> [LessonBar] {
        section.bars.filter { (from...to).contains($0.number) }
    }

    func notes(of section: LessonSection) -> [LessonNote] {
        section.notes.filter { (from...to).contains($0.bar) }
    }

    func columns(of section: LessonSection) -> [LessonColumn] {
        let bars = bars(of: section)
        guard let first = bars.first, let last = bars.last else { return [] }
        return (section.columns ?? []).filter { (first.beat..<last.endBeat).contains($0.beat) }
    }

    /// One rectangle for each line of music the bars sit on, on `page`.
    func rects(of section: LessonSection, onPage page: Int) -> [LessonRect] {
        LessonRect.runs(of: bars(of: section).filter { $0.page == page }.map(\.rect))
    }
}
