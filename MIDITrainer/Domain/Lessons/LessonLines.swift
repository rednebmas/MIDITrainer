import Foundation

/// How far up and down a line of music reaches, beyond its staves. Under a line is only its own music, which
/// ends just under its lowest notes. Over it are its chord symbols, and any label that opens it, up to where
/// the line before it ends.
nonisolated extension LessonSection {
    /// A stem down from a note at the top of a staff ends about this many staves under it.
    private static let stemsBelow = 0.4
    /// Room for the ledger lines under the lowest note head.
    private static let ledgersBelow = 0.15
    /// Room for chord symbols over music on a single line, which has no line above it to go by.
    private static let chordsAbove = 1.5

    /// What stands at an end of a line is within this many note heads of its bars: its bar number and brace
    /// before the staff, and the bar line or repeat sign that closes it, which no bar's rect takes in.
    private static let headsAtAnEnd = 2.0

    /// How far past its bars a line of music reaches at each end, as a share of the page's width.
    var lineEndReach: Double { Self.headsAtAnEnd * noteHeadWidth }

    /// The line that starts a staff, or joins the staves of a line, is drawn just before the first bar's rect:
    /// within this share of a note head, and well short of a brace.
    private static let headsToTheStartLine = 0.15

    /// How far before its first bar a line's own start line reaches, as a share of the page's width.
    var startLineReach: Double { Self.headsToTheStartLine * noteHeadWidth }

    /// How far down its first line of music the section's button stands, as a share of that line's height:
    /// level with the staves he plays. Nil when the button is not beside its own music, as for a step that
    /// borrows a score's bars and has its button at its line of text.
    var anchorLevel: Double? {
        guard let line = bars.first, line.page == anchor.page else { return nil }
        let level = (anchor.y - line.rect.y) / line.rect.height
        return (0...1).contains(level) ? level : nil
    }

    func lines(onPage page: Int) -> [LessonRect] {
        LessonRect.runs(of: bars.filter { $0.page == page }.map(\.rect))
    }

    /// Where the line of music that `line` is on ends, below.
    func musicBottom(ofLine line: LessonRect, onPage page: Int) -> Double {
        let lowest = notes.filter { $0.page == page && bar(numbered: $0.bar)?.rect.y == line.y }.map(\.rect.maxY).max() ?? 0
        return max(line.maxY + Self.stemsBelow * staffHeight, lowest + Self.ledgersBelow * staffHeight)
    }

    /// Where the line of music that `line` is on begins, above: where the line before it ends.
    func musicTop(ofLine line: LessonRect, onPage page: Int) -> Double {
        if let above = lines(onPage: page).last(where: { $0.maxY <= line.y }) {
            return musicBottom(ofLine: above, onPage: page)
        }
        return line.y - (lineGap.map { $0 - Self.stemsBelow * staffHeight } ?? Self.chordsAbove * staffHeight)
    }
}
