import SwiftUI

/// The toast at the bottom for a streak of clean passes that has reached the number he set. It shows each
/// streak the model marks for a few seconds, then goes by itself.
struct StreakToast: View {
    private static let seconds = 3.0

    @ObservedObject var model: LessonPageModel
    @State private var shown: CleanStreak.Mark?

    var body: some View {
        ZStack {
            if let shown {
                capsule(shown).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.35), value: shown)
        .onChange(of: model.streak) { _, mark in
            if let mark { shown = mark }
        }
        .task(id: shown) {
            try? await Task.sleep(for: .seconds(Self.seconds))
            if !Task.isCancelled { shown = nil }
        }
    }

    private func capsule(_ mark: CleanStreak.Mark) -> some View {
        HStack(spacing: 10) {
            GelDisc(symbol: "checkmark", tint: .green, size: 32, symbolSize: 14, isRaised: false)
            VStack(alignment: .leading, spacing: 0) {
                Text(mark.title).font(LessonInk.rounded(17)).monospacedDigit()
                Text(mark.detail).font(.system(size: 13)).foregroundStyle(LessonInk.soft)
            }
            .lineLimit(1)
        }
        .foregroundStyle(LessonInk.ink)
        .padding(.leading, 10)
        .padding(.trailing, 22)
        .frame(height: 52)
        .lessonGlass(in: Capsule())
        .accessibilityElement(children: .combine)
    }
}
