import Foundation

/// Finding bars by where they are on the page, for picking out bars to repeat.
nonisolated extension LessonBundle {
    /// The bar under a point. Sections can share bars, so the ones in `preferred` are tried first.
    func bar(atX x: Double, y: Double, onPage page: Int, preferring preferred: [LessonSection]) -> (section: LessonSection, bar: LessonBar)? {
        for section in preferred + sections {
            if let bar = section.bars.first(where: { $0.page == page && $0.rect.contains(x: x, y: y) }) {
                return (section, bar)
            }
        }
        return nil
    }

    /// Every place a control sits, for telling which ones crowd each other.
    var anchors: [LessonAnchor] {
        sections.map(\.anchor) + timers.map(\.anchor)
    }
}

nonisolated extension LessonSection {
    /// The bar of this section nearest a point on `page`: the nearest line first, then the nearest bar along it.
    func nearestBar(toX x: Double, y: Double, onPage page: Int) -> LessonBar? {
        let onPage = bars.filter { $0.page == page }
        let line = onPage.min { abs($0.rect.midY - y) < abs($1.rect.midY - y) }?.rect.y
        return onPage.filter { $0.rect.y == line }.min { $0.rect.distance(toX: x) < $1.rect.distance(toX: x) }
    }
}

nonisolated extension LessonRect {
    var midY: Double { y + height / 2 }

    func distance(toX pointX: Double) -> Double {
        abs(min(max(pointX, x), maxX) - pointX)
    }
}
