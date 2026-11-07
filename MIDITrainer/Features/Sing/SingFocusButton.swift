import SwiftUI

/// Toggles Focus: filled and orange while on, so it's obvious the drill won't move on.
struct SingFocusButton: View {
    @ObservedObject var model: SingModel

    var body: some View {
        if model.isFocused {
            button.buttonStyle(.borderedProminent).tint(.orange)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private var button: some View {
        Button {
            model.toggleFocus()
        } label: {
            Label(model.isFocused ? "Focus on" : "Focus", systemImage: model.isFocused ? "lock.fill" : "lock.open")
        }
        .controlSize(.large)
        .accessibilityValue(model.isFocused ? "On" : "Off")
    }
}
