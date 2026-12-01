import Foundation

/// Where he left a lesson: the page, the bars he had on repeat, and how far down a page too tall for the
/// screen he had scrolled, as a share of its height.
nonisolated struct LessonPlace: Equatable, Sendable {
    var page = 1
    var bars: BarSelection?
    var top = 0.0

    /// The place as it still stands in `lesson`, which may have come again with fewer pages or other bars.
    func fitted(to lesson: LessonBundle) -> LessonPlace {
        let page = min(max(page, 1), max(lesson.pages.count, 1))
        return LessonPlace(page: page, bars: bars(in: lesson), top: page == self.page ? min(max(top, 0), 1) : 0)
    }

    private func bars(in lesson: LessonBundle) -> BarSelection? {
        guard let bars, let section = lesson.section(bars.sectionId), !bars.bars(of: section).isEmpty else { return nil }
        return bars
    }
}
