import SwiftUI

/// How the Pencil writes, at the top of the page for a few seconds after he lifts it: undo, the eraser, the colors,
/// and hiding the ink. It goes with the eraser up too, and comes back when he lifts the Pencil again. It stays
/// while the ink is hidden, because a hidden page takes no Pencil and the pill is the only way to show it. Beside
/// another pill it has less room, and its buttons lose their words before it would run under that pill.
struct InkPillView: View {
    private static let shownSeconds = 4.0

    @ObservedObject var model: LessonPageModel
    @ObservedObject private var pencil: LessonPencil
    @State private var isRecent = false

    init(model: LessonPageModel) {
        self.model = model
        pencil = model.pencil
    }

    var body: some View {
        ZStack {
            if isRecent || pencil.isHidden {
                ViewThatFits(in: .horizontal) {
                    pill.labelStyle(.titleAndIcon)
                    pill.labelStyle(.iconOnly)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: isRecent || pencil.isHidden)
        .task(id: pencil.touchedAt) {
            guard pencil.touchedAt != nil else { return }
            isRecent = true
            try? await Task.sleep(for: .seconds(Self.shownSeconds))
            if !Task.isCancelled { isRecent = false }
        }
    }

    private var pill: some View {
        HStack(spacing: 2) {
            button("Undo", "arrow.uturn.backward", isOn: false) { pencil.undo(onPage: model.page) }
                .disabled(!pencil.canUndo(onPage: model.page))
            button("Eraser", "eraser", isOn: pencil.isErasing, action: pencil.toggleEraser)
            ForEach(LessonPencil.Ink.allCases, id: \.self, content: swatch)
            button(pencil.isHidden ? "Show" : "Hide", pencil.isHidden ? "eye" : "eye.slash", isOn: pencil.isHidden, action: pencil.toggleHidden)
        }
        .buttonStyle(.plain)
        .font(LessonInk.rounded(15, .semibold))
        .foregroundStyle(LessonInk.ink)
        .padding(.horizontal, 4)
        .frame(height: 44)
        .lessonGlass(in: Capsule())
    }

    private func button(_ title: String, _ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(isOn ? LessonInk.well : .clear, in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Capsule())
        }
    }

    /// A color to write in, ringed while it is the one the Pencil writes.
    private func swatch(_ ink: LessonPencil.Ink) -> some View {
        let isOn = pencil.ink == ink && !pencil.isErasing
        return Button { pencil.pick(ink) } label: {
            Circle().fill(Color(LessonInk.pencil(ink)))
                .frame(width: 20, height: 20)
                .frame(width: 30, height: 30)
                .overlay(Circle().strokeBorder(LessonInk.ink, lineWidth: 2).opacity(isOn ? 1 : 0))
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(ink.rawValue.capitalized)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
