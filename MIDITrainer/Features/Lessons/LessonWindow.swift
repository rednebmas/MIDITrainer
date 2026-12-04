import SwiftUI

/// The part of a page too tall for the screen that is showing.
struct LessonWindow: Equatable {
    /// This much of what was showing stays after a step, so he keeps his place.
    static let overlap: CGFloat = 120
    /// How much of the page above the music being played stays on screen when the page scrolls to it.
    static let readAhead: CGFloat = 120
    /// The room a line needs under its staves, for the words and the low notes written there.
    static let margin: CGFloat = 60
    /// A move shorter than this brings no new line on screen, so the page makes it only for staves cut off.
    static let worthwhile: CGFloat = 120

    var top: CGFloat = 0
    /// How far across a page he has zoomed into the left edge is.
    var left: CGFloat = 0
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

    /// Where the top goes for `line`, the line about to be played, of `music`, or nil when the page stays where
    /// it is. It stays while the line's staves are on screen with room under them, so pressing play with the
    /// first line showing moves nothing. It moves when the staves are cut off, or when the line is at the very
    /// bottom and the move is a worthwhile one: never a nudge near the end of the page.
    func top(following line: CGRect, of music: [CGRect]) -> CGFloat? {
        let target = min(Self.top(showing: line, of: music, height: height), max(pageHeight - height, 0))
        let cut = line.minY < top - 1 || line.maxY > top + height + 1
        let low = line.maxY + Self.margin > top + height + 1
        return cut || (low && abs(target - top) >= Self.worthwhile) ? target : nil
    }

    /// Where the top goes to show `line`, the line being played, of `music`. Music that fits on a screen of
    /// `height` is shown whole, so bars on repeat across a line break do not scroll back and forth. Taller
    /// music has its line near the top, with as much as the screen holds of what comes next under it.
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
        /// How far the scroll view has moved the page: nowhere, until it has said where it is.
        var corner: CGPoint { CGPoint(x: window?.left ?? 0, y: window?.top ?? 0) }
    }

    init(_ geometry: ScrollGeometry) {
        let insets = geometry.contentInsets
        top = geometry.contentOffset.y + insets.top
        left = geometry.contentOffset.x + insets.leading
        height = geometry.containerSize.height - insets.top - insets.bottom
        pageHeight = geometry.contentSize.height
    }
}
