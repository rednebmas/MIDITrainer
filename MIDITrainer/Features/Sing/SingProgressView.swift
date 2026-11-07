import Charts
import SwiftUI

/// Average centered miss and wobble width per day, to show whether both are shrinking.
struct SingProgressView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Progress")
                .font(.subheadline.weight(.semibold))
            if model.progress.isEmpty {
                Text("Your daily averages will show here after your first note.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                chart
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chart: some View {
        Chart {
            ForEach(model.progress) { day in
                mark(day: day, cents: day.averageMissCents, series: "Miss")
                if let wobble = day.averageWobbleCents {
                    mark(day: day, cents: wobble, series: "Wobble")
                }
            }
        }
        .chartForegroundStyleScale(["Miss": Color.blue, "Wobble": Color.orange])
        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisGridLine() } }
        .chartYAxisLabel("cents")
        .frame(minHeight: 110)
    }

    @ChartContentBuilder
    private func mark(day: SingDayProgress, cents: Double, series: String) -> some ChartContent {
        LineMark(x: .value("Day", day.day, unit: .day), y: .value("Cents", cents))
            .foregroundStyle(by: .value("Measure", series))
        PointMark(x: .value("Day", day.day, unit: .day), y: .value("Cents", cents))
            .foregroundStyle(by: .value("Measure", series))
    }
}
