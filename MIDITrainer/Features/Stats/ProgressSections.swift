import SwiftUI
import Charts

struct ProgressSummarySection: View {
    let summary: ProgressSummary?
    let streak: Int?

    var body: some View {
        Section("Your journey") {
            if let summary {
                HStack(alignment: .top, spacing: 32) {
                    summaryStat(value: "\(summary.totalQuestions)", label: "Questions answered")
                    summaryStat(value: "\(summary.daysPracticed)", label: "Days practiced")
                    summaryStat(value: "🔥 \(streak ?? 0)", label: "Day streak")
                    if let rate = summary.lifetimeFirstTryRate {
                        summaryStat(
                            value: rate.formatted(.percent.precision(.fractionLength(0))),
                            label: "Lifetime first-try"
                        )
                    }
                }
                Text("The day rolls over at \(PracticeDay.rolloverHour)am, so late-night sessions count toward the day they began.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Answer a question to start your journey.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func summaryStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value)
                .font(.title2.bold())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct DailyVolumeSection: View {
    let points: [DailyProgressPoint]

    var body: some View {
        Section("Questions per day") {
            if points.isEmpty {
                Text("No data yet")
                    .foregroundStyle(.secondary)
            } else {
                Chart(points) { point in
                    BarMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value("Questions", point.questionCount)
                    )
                    .cornerRadius(2)
                }
                .frame(height: 180)
            }
        }
    }
}

struct AccuracyTrendSection: View {
    let points: [DailyProgressPoint]

    var body: some View {
        Section("First-try accuracy over time") {
            if points.count < 2 {
                Text("Practice on a few different days to see your trend.")
                    .foregroundStyle(.secondary)
            } else {
                Chart(points) { point in
                    LineMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value("Accuracy", point.accuracy)
                    )
                    .interpolationMethod(.monotone)
                    PointMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value("Accuracy", point.accuracy)
                    )
                    .symbolSize(30)
                }
                .chartYScale(domain: 0...1)
                .chartYAxis {
                    AxisMarks(values: .automatic) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(v, format: .percent.precision(.fractionLength(0)))
                            }
                        }
                    }
                }
                .frame(height: 180)
                Text("Share of questions answered perfectly on the first try, per practice day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
