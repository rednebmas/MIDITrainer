import SwiftUI

/// A repeat sign as music writes it: a thin bar on the bar line, a thick bar outside it, and two dots inside it
/// on the top staff and on the bottom one. Sizes are the options page's numbers on a 1024-point page, with
/// the bars kept short enough to stay clear of the chord symbols over the next bar.
struct RepeatSign {
    private static let thinWidth = 1.5
    private static let thinOverhang = 4.0
    private static let thickWidth = 4.5
    private static let thickOverhang = 7.0
    private static let dotRadius = 2.6
    /// How far the thick bar and the dots sit either side of the bar line.
    private static let reach = 6.4
    /// A sign that opens a line stands this far before the staff, so its dots are not on the clef.
    private static let clearOfClef = 11.0

    /// The line of music the sign stands on, every staff of it.
    let line: CGRect
    let isStart: Bool
    /// Whether the first bar it encloses is the first of its line, where the clef is.
    var opensLine = false
    let staffHeight: CGFloat
    let scale: CGFloat

    private var barLine: CGFloat {
        isStart ? line.minX - (opensLine ? Self.clearOfClef * scale : 0) : line.maxX
    }
    /// Toward the bars the sign encloses.
    private var inward: CGFloat { isStart ? 1 : -1 }

    /// Two dots either side of the middle line of the top staff, and of the bottom staff when there is another.
    var dots: [CGPoint] {
        let staff = min(staffHeight, line.height)
        let x = barLine + inward * Self.reach * scale
        return [line.minY + staff / 2, line.maxY - staff / 2].flatMap { middle in
            [-staff / 8, staff / 8].map { CGPoint(x: x, y: middle + $0) }
        }
    }

    var path: Path {
        var path = Path()
        path.addRect(bar(at: barLine, width: Self.thinWidth, overhang: Self.thinOverhang))
        let thick = bar(at: barLine - inward * Self.reach * scale, width: Self.thickWidth, overhang: Self.thickOverhang)
        path.addRoundedRect(in: thick, cornerSize: CGSize(width: thick.width / 2, height: thick.width / 2))
        let radius = Self.dotRadius * scale
        for dot in dots {
            path.addEllipse(in: CGRect(x: dot.x - radius, y: dot.y - radius, width: radius * 2, height: radius * 2))
        }
        return path
    }

    private func bar(at x: CGFloat, width: Double, overhang: Double) -> CGRect {
        CGRect(x: x - width * scale / 2, y: line.minY, width: width * scale, height: line.height)
            .insetBy(dx: 0, dy: -overhang * scale)
    }
}
