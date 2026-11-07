import SwiftUI

/// How the last note went: the settled center, time in the zone, and wobble width.
struct SingResultView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            HStack(alignment: .top, spacing: 24) {
                stat(value: center, label: "Center")
                stat(value: zoneShare, label: "In zone")
                stat(value: wobble, label: "Wobble")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: String {
        model.lastResult.map { "Last note: \(NoteName.label(midiNote: $0.targetMidi))" } ?? "Last note"
    }

    private var center: String {
        guard let cents = model.lastResult?.grade.centerCents else { return "–" }
        let rounded = Int(cents.rounded())
        if rounded == 0 { return "On pitch" }
        return "\(abs(rounded))¢ \(rounded > 0 ? "sharp" : "flat")"
    }

    private var zoneShare: String {
        model.lastResult.map { $0.grade.zoneShare.formatted(.percent.precision(.fractionLength(0))) } ?? "–"
    }

    private var wobble: String {
        model.lastResult?.grade.wobbleCents.map { "\(Int($0.rounded()))¢" } ?? "–"
    }

    private func stat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.monospacedDigit().weight(.semibold))
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
