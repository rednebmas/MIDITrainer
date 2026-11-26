import Charts
import SwiftUI

struct TunervalHistoryView: View {
    @StateObject private var model = TunervalHistoryModel()
    @State private var selectedIndex: Int?

    var body: some View {
        List {
            Section {
                Picker("Interval", selection: $model.interval) {
                    Text("All intervals average").tag(Int?.none)
                    ForEach(model.intervals, id: \.self) { interval in
                        Text(IntervalName.title(semitones: interval) + " " + IntervalName.label(semitones: interval))
                            .tag(Int?.some(interval))
                    }
                }
                Picker("Range", selection: $model.range) {
                    ForEach(TunervalHistoryRange.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Difficulty") {
                if model.points.isEmpty {
                    Text("No answers in this range yet.").foregroundStyle(.secondary)
                } else {
                    TunervalHistoryChart(points: model.points, selectedIndex: $selectedIndex)
                    if let point = selectedPoint {
                        TunervalAnswerDetail(point: point, isAverage: model.isAverage)
                    }
                }
            }
            TunervalIntervalScoresSection(model: model)
        }
        .navigationTitle("Tunerval")
        .onAppear(perform: model.refresh)
        .onChange(of: model.points) { selectedIndex = nil }
    }

    private var selectedPoint: TunervalHistoryPoint? {
        selectedIndex.flatMap { index in model.points.indices.contains(index) ? model.points[index] : nil }
    }
}

private struct TunervalHistoryChart: View {
    let points: [TunervalHistoryPoint]
    @Binding var selectedIndex: Int?

    var body: some View {
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Answer", point.index), y: .value("Cents", point.cents))
                    .foregroundStyle(.linearGradient(colors: [.accentColor.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Answer", point.index), y: .value("Cents", point.cents))
            }
            if let selectedIndex {
                RuleMark(x: .value("Answer", selectedIndex)).foregroundStyle(.secondary)
            }
        }
        .chartYScale(domain: 0...TunervalDifficulty.maximumCents)
        .chartYAxis {
            AxisMarks(values: [0, 25, 50, 75, 100]) { value in
                AxisGridLine()
                AxisValueLabel { Text("±\(value.as(Int.self) ?? 0)¢") }
            }
        }
        .chartXAxis(.hidden)
        .chartXSelection(value: $selectedIndex)
        .frame(height: 220)
    }
}

private struct TunervalAnswerDetail: View {
    let point: TunervalHistoryPoint
    let isAverage: Bool

    var body: some View {
        let entry = point.entry
        VStack(alignment: .leading, spacing: 4) {
            if isAverage {
                LabeledContent("Average", value: point.cents.centsLabel)
                LabeledContent("Interval", value: IntervalName.label(semitones: entry.interval))
            }
            LabeledContent("Difficulty", value: entry.difficultyCents.centsLabel)
            LabeledContent("Result", value: result(entry))
            LabeledContent("Time to answer", value: "\(entry.secondsToAnswer.formatted(.number.precision(.fractionLength(1)))) s")
            if !entry.isCorrect {
                LabeledContent("Listens after miss", value: "\(entry.listensAfterMiss)")
            }
            LabeledContent("Date", value: entry.at.formatted(date: .numeric, time: .shortened))
        }
        .font(.subheadline)
    }

    private func result(_ entry: TunervalHistoryEntry) -> String {
        entry.isCorrect ? "Correct" : "Said \(entry.givenAnswer.displayName), was \(entry.correctAnswer.displayName)"
    }
}

private struct TunervalIntervalScoresSection: View {
    @ObservedObject var model: TunervalHistoryModel

    var body: some View {
        Section("By interval") {
            ForEach(model.intervals, id: \.self) { interval in
                let score = model.scoreboard[interval]
                HStack {
                    Text(IntervalName.label(semitones: interval)).frame(width: 52, alignment: .leading)
                    Spacer()
                    stat("now", score.cents.centsLabel)
                    stat("best", score.bestCents.centsLabel)
                    stat("answers", "\(score.answerCount)")
                }
                .monospacedDigit()
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(value)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(minWidth: 64, alignment: .trailing)
    }
}
