import SwiftUI

/// Per-interval record in the Harmony drill, so weak intervals stand out.
struct HarmonyIntervalsView: View {
    @ObservedObject var model: SingModel

    private static let weakMissCents = SungNoteGrade.zoneCents
    private static let weakSkipRate = 0.25

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("By interval")
                .font(.subheadline.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                GridRow {
                    ForEach(["", "Miss", "Time to hold", "Skipped"], id: \.self) { header in
                        Text(header).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(HarmonyInterval.allCases) { interval in
                    row(interval, stats: model.intervalStats.first { $0.interval == interval })
                }
            }
            .font(.subheadline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ interval: HarmonyInterval, stats: HarmonyIntervalStats?) -> some View {
        GridRow {
            Text(interval.name)
            Text(stats?.averageMissCents.map { "\(Int($0.rounded()))¢" } ?? "–")
                .foregroundStyle(isWeak(stats?.averageMissCents, over: Self.weakMissCents) ? .orange : .primary)
            Text(stats?.averageSecondsToHold.map { "\($0.formatted(.number.precision(.fractionLength(1)))) s" } ?? "–")
            Text(stats.map { $0.skipRate.formatted(.percent.precision(.fractionLength(0))) } ?? "–")
                .foregroundStyle(isWeak(stats?.skipRate, over: Self.weakSkipRate) ? .orange : .primary)
        }
    }

    private func isWeak(_ value: Double?, over limit: Double) -> Bool {
        (value ?? 0) > limit
    }
}
