import SwiftUI

/// Toggles Focus: filled and orange while on, so it's obvious the drill won't move on.
struct SingFocusButton: View {
    @ObservedObject var model: SingModel

    var body: some View {
        Button {
            model.toggleFocus()
        } label: {
            Label(model.isFocused ? "Focus on" : "Focus", systemImage: model.isFocused ? "lock.fill" : "lock.open")
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(model.isFocused ? Color.white : Color.primary)
                .singPill(fill: model.isFocused ? .orange : .singSurface)
        }
        .buttonStyle(SingPressStyle())
        .animation(.snappy(duration: 0.2), value: model.isFocused)
        .accessibilityValue(model.isFocused ? "On" : "Off")
    }
}
