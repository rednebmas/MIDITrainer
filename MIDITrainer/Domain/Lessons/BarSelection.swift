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

    /// Where the section's button stands on `page` while these bars repeat: in the margin of the first line of
    /// them there, as far down that line as its own anchor is down the section's first. Nil when none of them
    /// are on the page, and for a section whose button is not beside its own music.
    func anchor(of section: LessonSection, onPage page: Int) -> LessonAnchor? {
        guard sectionId == section.id, let level = section.anchorLevel else { return nil }
        return rects(of: section, onPage: page).first.map {
            LessonAnchor(page: page, x: section.anchor.x, y: $0.y + level * $0.height)
        }
    }

    /// The part of `page` left bright while the bars are on repeat: each line's bars with their chord symbols
    /// and notes off the staff, and nothing of the next line, so the windows of adjacent lines join. Where the
    /// bars run on from one line to the next, what stands at those ends of the lines is lit too. At the two
    /// ends of the bars the window stops, because a repeat sign stands there; bars that open a line still
    /// take in the line that starts its staff. `withTicks` takes in the rows under a line where his timing is drawn.
    func spotlight(of section: LessonSection, onPage page: Int, withTicks: Bool = false) -> [LessonRect] {
        let bars = bars(of: section)
        let runs = rects(of: section, onPage: page)
        let atTheSign = bars.first.map(section.opensItsLine) == true ? section.startLineReach : 0
        return runs.enumerated().map { index, run in
            let before = index > 0 || bars.first?.page != page ? section.lineEndReach : atTheSign
            let after = index < runs.count - 1 || bars.last?.page != page ? section.lineEndReach : 0
            let top = section.musicTop(ofLine: run, onPage: page)
            let ticks = withTicks ? section.ticksBottom(ofLine: run, onPage: page) : nil
            let height = max(section.musicBottom(ofLine: run, onPage: page), ticks ?? 0) - top
            return LessonRect(x: run.x - before, y: top, width: before + run.width + after, height: height)
        }
    }
}
