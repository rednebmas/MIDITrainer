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

    /// One rectangle for each line of music the bars sit on, on `page`.
    func rects(of section: LessonSection, onPage page: Int) -> [LessonRect] {
        let lines = Dictionary(grouping: bars(of: section).filter { $0.page == page }, by: { $0.rect.y })
        return lines.keys.sorted().compactMap { line in
            guard let bars = lines[line], let left = bars.map(\.rect.x).min(), let right = bars.map(\.rect.maxX).max() else { return nil }
            return LessonRect(x: left, y: line, width: right - left, height: bars[0].rect.height)
        }
    }
}
