import SwiftUI

/// How the last note went: the settled center, time in the zone, wobble, and time to hold it.
struct SingResultView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            HStack(alignment: .top, spacing: 20) {
                stat(value: center, label: "Center")
                stat(value: zoneShare, label: "In zone")
                stat(value: wobble, label: "Wobble")
                stat(value: timeToHold, label: "Time to hold")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var grade: SungNoteGrade? { model.lastResult?.grade }

    private var title: String {
        guard let result = model.lastResult else { return "Last note" }
        let name = NoteName.label(midiNote: result.prompt.target)
        let note = result.prompt.harmony.map {
            "Last: \($0.interval.name) \($0.directionWord) \(NoteName.label(midiNote: $0.root)), \(name)"
        } ?? "Last note: \(name)"
        return result.grade == nil ? "\(note), skipped" : note
    }

    private var center: String {
        guard let cents = grade?.centerCents else { return "–" }
        let rounded = Int(cents.rounded())
        if rounded == 0 { return "On pitch" }
        return "\(abs(rounded))¢ \(rounded > 0 ? "sharp" : "flat")"
    }

    private var zoneShare: String {
        grade.map { $0.zoneShare.formatted(.percent.precision(.fractionLength(0))) } ?? "–"
    }

    private var wobble: String {
        grade?.wobbleCents.map { "\(Int($0.rounded()))¢" } ?? "–"
    }

    private var timeToHold: String {
        model.lastResult?.secondsToHold.map { "\($0.formatted(.number.precision(.fractionLength(1)))) s" } ?? "–"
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
