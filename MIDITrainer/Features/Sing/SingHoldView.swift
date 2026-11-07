import SwiftUI

/// Progress toward holding the note in the zone, and which way to move when off.
struct SingHoldView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(holdLabel)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                Spacer()
                Text(hint.text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(hint.color)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(Color.green)
                        .frame(width: geometry.size.width * model.live.holdProgress)
                }
            }
            .frame(height: 18)
            .animation(.linear(duration: 0.05), value: model.live.holdProgress)
        }
        .opacity(model.phase == .sing ? 1 : 0.4)
        .accessibilityElement(children: .combine)
    }

    private var holdSeconds: Double { model.settingsStore.singingHoldSeconds }

    private var holdLabel: String {
        let held = model.live.holdProgress * holdSeconds
        let hold = "Hold \(held.formatted(.number.precision(.fractionLength(1)))) / \(holdSeconds.formatted(.number.precision(.fractionLength(1)))) s"
        return model.isFocused ? "\(hold)   Held ×\(model.live.focusedHolds)" : hold
    }

    private var hint: (text: String, color: Color) {
        guard model.phase == .sing else { return ("", .secondary) }
        if model.live.keysDown { return ("Keys down: release to be graded", SingPitchGraphView.keysColor) }
        guard let cents = model.live.smoothedCents else { return ("", .secondary) }
        if cents > SungNoteGrade.zoneCents { return ("Sharp: come down", .orange) }
        if cents < -SungNoteGrade.zoneCents { return ("Flat: come up", .orange) }
        return ("In the zone", .green)
    }
}
