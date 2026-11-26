import SwiftUI
import Charts
import Combine

struct StatsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @StateObject private var model = StatsModel()
    @State private var activeAlert: StatsAlert?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Scope", selection: $model.scope) {
                        ForEach(StatsModel.Scope.allCases, id: \.self) { scope in
                            Text(scope.rawValue).tag(scope)
                        }
                    }
                    .pickerStyle(.menu)
                }
                
                ProgressSummarySection(summary: model.progressSummary, streak: model.practiceDayStreak)

                Section("Tunerval") {
                    NavigationLink("Pitch discrimination history") { TunervalHistoryView() }
                }

                DailyVolumeSection(points: model.dailyProgress)

                AccuracyTrendSection(points: model.dailyProgress)

                FirstTrySection(firstTry: model.firstTryAccuracy)

                QueueStrengthSection(strength: model.queueStrength)

                QueueStrengthTrendSection(points: model.queueStrengthTrend)

                RecoverySection(recovery: model.recoveryStats)

                RecoveryTrendSection(trend: model.recoveryTrend)

                NavigationLink("Recovery distribution") {
                    RecoveryDistributionView(buckets: model.recoveryDistribution)
                }

                StatsChartSection(
                    title: "Mistake rate by degree",
                    buckets: model.degreeBuckets,
                    xLabel: "Degree"
                )

                StatsChartSection(
                    title: "Mistake rate by interval",
                    buckets: model.intervalBuckets,
                    xLabel: "Interval",
                    showCounts: true
                )

                StatsChartSection(
                    title: "Mistake rate by note index",
                    buckets: model.noteIndexBuckets,
                    xLabel: "Note index"
                )
            }
            .navigationTitle("Stats")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button(role: .destructive) {
                            activeAlert = .confirmReset
                        } label: {
                            Label("Reset my history", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .imageScale(.large)
                    }
                }
            }
            .alert(item: $activeAlert) { alert in
                switch alert {
                case .confirmReset:
                    return Alert(
                        title: Text("Reset history?"),
                        message: Text("This will clear your practice attempts, sessions, sequences, queued mistakes, queue strength history, and daily progress."),
                        primaryButton: .destructive(Text("Reset my history")) {
                            model.resetHistory()
                            settingsStore.resetDailyStats()
                        },
                        secondaryButton: .cancel()
                    )
                case .resetError(let message):
                    return Alert(
                        title: Text("Reset failed"),
                        message: Text(message),
                        dismissButton: .default(Text("OK"))
                    )
                }
            }
            .onAppear {
                model.refresh()
            }
            .onReceive(settingsStore.$settings) { newSettings in
                model.updateCurrentSettings(newSettings)
            }
            .onReceive(model.$resetError.compactMap { $0 }) { errorMessage in
                activeAlert = .resetError(errorMessage)
            }
        }
    }
}

private enum StatsAlert: Identifiable {
    case confirmReset
    case resetError(String)

    var id: String {
        switch self {
        case .confirmReset:
            return "confirmReset"
        case .resetError(let message):
            return "resetError_\(message)"
        }
    }
}

private struct FirstTrySection: View {
    let firstTry: FirstTryAccuracy?

    var body: some View {
        Section("First-try accuracy (current settings)") {
            if let firstTry {
                let percent = firstTry.rate
                VStack(alignment: .leading, spacing: 6) {
                    Text(percent, format: .percent.precision(.fractionLength(0)))
                        .font(.title2.bold())
                    Text("Based on the last \(firstTry.totalCount) sequence\(firstTry.totalCount == 1 ? "" : "s") for these settings.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("No sequences yet for these settings.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct QueueStrengthSection: View {
    let strength: QueueStrength?

    var body: some View {
        Section("Melody queue strength") {
            if let strength {
                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(strength.averageClearance.map { String(format: "%.1f", $0) } ?? "—")
                            .font(.title2.bold())
                        Text("Average clearance")
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(strength.activeCount)")
                            .font(.title2.bold())
                        Text("In queue")
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Average re-ask gap across queued melodies — rising means you're holding melodies over longer stretches.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("No queue data yet.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct QueueStrengthTrendSection: View {
    let points: [DailyQueueStrengthPoint]

    private var chartPoints: [DailyQueueStrengthPoint] {
        points.filter { $0.averageClearance != nil }
    }

    var body: some View {
        Section("Queue strength over time") {
            if chartPoints.count < 2 {
                Text("Practice on a few different days to see your trend.")
                    .foregroundStyle(.secondary)
            } else {
                Chart(chartPoints) { point in
                    LineMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value("Average clearance", point.averageClearance ?? 0)
                    )
                    .interpolationMethod(.monotone)
                    PointMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value("Average clearance", point.averageClearance ?? 0)
                    )
                    .symbolSize(30)
                }
                .frame(height: 180)
                Text("Average re-ask gap across queued melodies at the end of each practice day. History before today is estimated from your attempt records.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StatsChartSection: View {
    let title: String
    let buckets: [StatBucket]
    let xLabel: String
    var showCounts: Bool = false

    var body: some View {
        Section(title) {
            if buckets.isEmpty {
                Text("No data yet")
                    .foregroundStyle(.secondary)
            } else {
                Chart(buckets, id: \.label) { bucket in
                    BarMark(
                        x: .value(xLabel, bucket.label),
                        y: .value("Mistake rate", bucket.rate)
                    )
                    .annotation(position: .top, alignment: .center) {
                        if showCounts && bucket.total > 0 {
                            Text("\(bucket.total)")
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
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
                .frame(height: 220)
            }
        }
    }
}
