import Foundation

/// A time through that is kept and counts for nothing: one on bars on repeat, one he left before its end, or
/// one the keyboard played along with.
/// It is the body of a `pass` result with the pass one level down, so a build that reads that body as a
/// `LessonPass` finds none there and cannot take it for a pass through the section.
nonisolated struct PartialPass: Codable, Equatable, Sendable {
    struct Bars: Codable, Equatable, Sendable {
        let from: Int
        let to: Int
    }

    /// What he played, judged as a pass through the section is.
    let pass: LessonPass
    /// The first and last of the bars on repeat, as numbered on the page. Nil for the whole section.
    let bars: Bars?
    /// The bar the music was on when he left it. Nil when he played it to its end.
    let leftAtBar: Int?

    /// Nil for the whole section played to its end by himself, which is a pass and is kept as one.
    init?(_ pass: LessonPass, bars: BarSelection?, leftAtBar: Int?) {
        guard bars != nil || leftAtBar != nil || pass.playAlong == true else { return nil }
        self.pass = pass
        self.bars = bars.map { Bars(from: $0.from, to: $0.to) }
        self.leftAtBar = leftAtBar
    }
}
