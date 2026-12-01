import SwiftUI

/// The part of a page too tall for the screen that is showing.
struct LessonWindow: Equatable {
    /// This much of what was showing stays after a step, so he keeps his place.
    static let overlap: CGFloat = 120
    /// How much of the page above the music being played stays on screen when the page scrolls to it.
    static let readAhead: CGFloat = 120

    var top: CGFloat = 0
    var height: CGFloat = 0
    var pageHeight: CGFloat = 0

    /// How far down the page the top is, as a share of the page's height.
    var share: Double { pageHeight > 0 ? top / pageHeight : 0 }

    /// Where the top goes for a step on (1) or back (-1), or nil when the page has no more that way.
    func step(_ direction: Int) -> CGFloat? {
        let stride = max(height - Self.overlap, height / 2)
        let target = min(max(top + CGFloat(direction) * stride, 0), max(pageHeight - height, 0))
        return abs(target - top) > 1 ? target : nil
    }

    /// Where the top goes to show `line`, the line being played, of `music`. Music that fits on a screen of
    /// `height` is shown whole and held still, so bars on repeat across a line break do not scroll back and
    /// forth. Taller music is followed line by line.
    static func top(showing line: CGRect, of music: [CGRect], height: CGFloat) -> CGFloat {
        let all = music.reduce(line) { $0.union($1) }
        let fits = all.height + 2 * readAhead <= height
        return max((fits ? all.minY : line.minY) - readAhead, 0)
    }
}

extension LessonWindow {
    /// What the scroll view last said is showing. A plain object, so that scrolling redraws nothing.
    final class Seen {
        var window: LessonWindow?
    }

    init(_ geometry: ScrollGeometry) {
        let insets = geometry.contentInsets
        top = geometry.contentOffset.y + insets.top
        height = geometry.containerSize.height - insets.top - insets.bottom
        pageHeight = geometry.contentSize.height
    }
}
