import SwiftUI

/// A control in the page's left margin, with its button's center on its anchor: the button with its details
/// under it. When the next control down is too close for that, it takes a smaller form.
struct MarginStack<Face: View, Details: View>: View {
    /// The smaller form.
    enum Tight {
        /// The details beside the button, on one line that must fit between the screen's edge and the anchor.
        case beside
        /// The same button with one line of details under it, which the sheet leaves room for. Where a page
        /// has less, the stack keeps only this much of its size.
        case below(fit: Double)
    }

    let anchor: LessonAnchor
    let layout: LessonPageLayout
    let lesson: LessonBundle
    var tight = Tight.beside
    @ViewBuilder let face: (_ size: CGFloat) -> Face
    @ViewBuilder let details: (_ isCompact: Bool) -> Details

    private var scale: CGFloat { layout.controlScale }

    var body: some View {
        let point = layout.point(anchor)
        let isCrowded = layout.isCrowded(anchor, among: lesson.anchors)
        if case .below(let fit) = tight {
            stack(fit: fit, isCompact: isCrowded, at: point.y)
        } else if !isCrowded {
            stack(fit: 1, isCompact: false, at: point.y)
        } else {
            let width = max(point.x - 4 * scale, 40)
            HStack(spacing: 3 * scale) {
                face(20 * scale).frame(width: 20 * scale)
                details(true)
            }
            .frame(width: width, alignment: .trailing)
            .position(x: width / 2, y: point.y)
        }
    }

    private func stack(fit: Double, isCompact: Bool, at y: CGFloat) -> some View {
        VStack(spacing: scale) {
            face(30 * scale).frame(width: 44 * scale, height: 36 * scale)
            details(isCompact)
        }
        .fixedSize()
        .frame(height: 36 * scale, alignment: .top)
        .scaleEffect(fit)
        .position(x: layout.marginX, y: y)
    }
}
