import SwiftUI

/// How the Pencil writes, at the top of the page for a few seconds after he lifts it: undo, the eraser, the red,
/// and hiding the ink. It stays while the eraser is up or the ink is hidden, so he can put either back.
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
            if isRecent || pencil.isErasing || pencil.isHidden {
                pill.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: isRecent || pencil.isErasing || pencil.isHidden)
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
            button("Red", "pencil.tip", isOn: pencil.ink == .red, tint: Color(LessonInk.redPencil), action: pencil.toggleRed)
            button(pencil.isHidden ? "Show" : "Hide", pencil.isHidden ? "eye" : "eye.slash", isOn: pencil.isHidden, action: pencil.toggleHidden)
        }
        .buttonStyle(.plain)
        .font(LessonInk.rounded(15, .semibold))
        .foregroundStyle(LessonInk.ink)
        .padding(.horizontal, 4)
        .frame(height: 44)
        .lessonGlass(in: Capsule())
    }

    private func button(_ title: String, _ symbol: String, isOn: Bool, tint: Color = LessonInk.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .foregroundStyle(isOn ? tint : LessonInk.ink)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(isOn ? LessonInk.well : .clear, in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Capsule())
        }
    }
}
