import SwiftUI

/// A control in the page's left margin, with its button's center on its anchor: the button with its details
/// under it. When the next control down is too close for that, it takes a smaller form.
struct MarginStack<Face: View, Details: View>: View {
    /// The smaller form.
    enum Tight {
        /// The details beside the button, on one line that must fit between the screen's edge and the anchor.
        case beside
        /// A button small enough for one line of details to fit under it, above the next line's button.
        case below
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
        if !layout.isCrowded(anchor, among: lesson.anchors) {
            stack(face: 30, in: CGSize(width: 44, height: 36), isCompact: false, at: point.y)
        } else if tight == .below {
            stack(face: 13, in: CGSize(width: 13, height: 13), isCompact: true, at: point.y)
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

    private func stack(face size: CGFloat, in box: CGSize, isCompact: Bool, at y: CGFloat) -> some View {
        VStack(spacing: isCompact ? 0 : scale) {
            face(size * scale).frame(width: box.width * scale, height: box.height * scale)
            details(isCompact)
        }
        .fixedSize()
        .frame(height: box.height * scale, alignment: .top)
        .position(x: layout.marginX, y: y)
    }
}
