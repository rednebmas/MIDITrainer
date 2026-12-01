import SwiftUI

/// The streak the model last marked, for as long as it is shown: a few seconds, then nil. The toast and the
/// repeat signs show it for the same time.
private struct ShownStreak: ViewModifier {
    private static let seconds = 3.0

    @ObservedObject var model: LessonPageModel
    @Binding var shown: CleanStreak.Mark?

    func body(content: Content) -> some View {
        content
            .onChange(of: model.streak) { _, mark in
                if let mark { shown = mark }
            }
            .task(id: shown) {
                try? await Task.sleep(for: .seconds(Self.seconds))
                if !Task.isCancelled { shown = nil }
            }
    }
}

extension View {
    func showing(streakOf model: LessonPageModel, in shown: Binding<CleanStreak.Mark?>) -> some View {
        modifier(ShownStreak(model: model, shown: shown))
    }
}
