import Charts
import SwiftUI

/// Average centered miss and wobble width per day, to show whether both are shrinking.
struct SingProgressView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        SingCard(title: "Progress") {
            if model.progress.isEmpty {
                Text("Your daily averages will show here after your first note.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                chart
            }
        }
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
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: dayStride)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)¢") }
            }
        }
        .frame(height: 140)
    }

    private var dayStride: Int {
        guard let first = model.progress.first?.day, let last = model.progress.last?.day else { return 1 }
        let days = Calendar.current.dateComponents([.day], from: first, to: last).day ?? 0
        return max(1, abs(days) / 4)
    }

    @ChartContentBuilder
    private func mark(day: SingDayProgress, cents: Double, series: String) -> some ChartContent {
        LineMark(x: .value("Day", day.day, unit: .day), y: .value("Cents", cents))
            .foregroundStyle(by: .value("Measure", series))
            .interpolationMethod(.monotone)
        PointMark(x: .value("Day", day.day, unit: .day), y: .value("Cents", cents))
            .foregroundStyle(by: .value("Measure", series))
            .symbolSize(36)
    }
}
