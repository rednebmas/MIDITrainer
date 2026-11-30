import SwiftUI

/// The bars picked out to repeat: a highlight on each line of them, and the chip that names and plays them.
struct BarSelectionView: View {
    @ObservedObject var model: LessonPageModel
    let layout: LessonPageLayout

    private var scale: CGFloat { layout.scale }

    var body: some View {
        if let selection = model.selection, let section = model.selectedSection {
            let rects = selection.rects(of: section, onPage: model.page).map(layout.rect)
            ForEach(rects.indices, id: \.self) { index in
                highlight(rects[index])
            }
            if let last = rects.last {
                chip(selection, section)
                    .fixedSize()
                    .padding(.leading, last.minX)
                    .frame(width: layout.pageSize.width, alignment: .leading)
                    .position(x: layout.pageSize.width / 2, y: last.maxY + 33 * scale)
            }
        }
    }

    private func highlight(_ rect: CGRect) -> some View {
        let frame = rect.insetBy(dx: 0, dy: -9 * scale)
        return RoundedRectangle(cornerRadius: 10 * scale, style: .continuous)
            .fill(LessonInk.blue.opacity(0.13))
            .overlay(RoundedRectangle(cornerRadius: 10 * scale, style: .continuous).strokeBorder(LessonInk.deepBlue.opacity(0.55), lineWidth: 2))
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }

    private func chip(_ selection: BarSelection, _ section: LessonSection) -> some View {
        HStack(spacing: 6) {
            Button { model.play(section) } label: {
                Label("Repeat \(selection.label)", systemImage: "repeat")
                    .font(.system(size: 13, weight: .bold))
                    .labelStyle(.titleAndIcon)
            }
            Button(action: model.clearSelection) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.25), in: Circle())
            }
            .accessibilityLabel("Stop repeating these bars")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 32)
        .background(GelFill(shape: Capsule()))
    }
}
