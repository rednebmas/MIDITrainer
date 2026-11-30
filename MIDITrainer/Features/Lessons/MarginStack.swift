import SwiftUI

/// A control in the page's left margin, with its button's center on its anchor: the button with its details
/// under it, or beside it in a smaller, one-line form when the next control down is too close for the stack.
/// The one-line form must fit between the screen's edge and the anchor.
struct MarginStack<Face: View, Details: View>: View {
    let anchor: LessonAnchor
    let layout: LessonPageLayout
    let lesson: LessonBundle
    @ViewBuilder let face: (_ size: CGFloat) -> Face
    @ViewBuilder let details: (_ isCompact: Bool) -> Details

    private var scale: CGFloat { layout.controlScale }

    var body: some View {
        let point = layout.point(anchor)
        if layout.isCrowded(anchor, among: lesson.anchors) {
            let width = max(point.x - 4 * scale, 40)
            HStack(spacing: 3 * scale) {
                face(20 * scale).frame(width: 20 * scale)
                details(true)
            }
            .frame(width: width, alignment: .trailing)
            .position(x: width / 2, y: point.y)
        } else {
            VStack(spacing: scale) {
                face(30 * scale).frame(width: 44 * scale, height: 36 * scale)
                details(false)
            }
            .fixedSize()
            .frame(height: 36 * scale, alignment: .top)
            .position(x: layout.marginX, y: point.y)
        }
    }
}
