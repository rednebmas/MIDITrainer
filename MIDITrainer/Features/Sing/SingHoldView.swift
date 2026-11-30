import SwiftUI

/// Progress toward holding the note in the zone.
struct SingHoldView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        SingMeter(
            title: model.isFocused ? "Held ×\(model.live.focusedHolds)" : "Hold",
            value: "\(seconds(model.live.holdProgress * holdSeconds)) / \(seconds(holdSeconds)) s",
            fraction: model.live.holdProgress,
            color: .green
        )
        .animation(.linear(duration: 0.05), value: model.live.holdProgress)
    }

    private var holdSeconds: Double { model.settingsStore.singingHoldSeconds }

    private func seconds(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }
}
