import SwiftUI
import Charts

struct CardHistorySheet: View {
    @ObservedObject var model: PracticeModel

    var body: some View {
        NavigationStack {
            Group {
                if let history = model.cardHistory {
                    CardHistoryContent(history: history, titleRevealed: model.isSourceNameRevealed)
                } else {
                    ContentUnavailableView(
                        "No History Yet",
                        systemImage: "music.note.list",
                        description: Text("Play a melody to see its history here.")
                    )
                }
            }
            .navigationTitle("This Melody")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct CardHistoryContent: View {
    let history: CardHistory
    let titleRevealed: Bool

    private var title: String {
        guard titleRevealed, let sourceTitle = history.sourceTitle else { return "Current melody" }
        return sourceTitle
    }

    private var correctCount: Int {
        history.askings.filter(\.wasCorrect).count
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.headline)
                    Text("Asked \(history.askings.count)× · \(correctCount) right · \(history.askings.count - correctCount) wrong")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let dueIn = history.dueInQuestions {
                    Label(
                        dueIn == 0 ? "Due for re-ask now" : "Due again in \(dueIn) question\(dueIn == 1 ? "" : "s")",
                        systemImage: "clock.arrow.circlepath"
                    )
                    .foregroundStyle(.orange)
                }
            }

            ClearanceCurveSection(curve: history.clearanceCurve)

            Section("Attempts") {
                if history.askings.isEmpty {
                    Text("This melody hasn't been completed yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(history.askings.reversed()) { asking in
                        AskingRow(asking: asking)
                    }
                }
            }
        }
    }
}

private struct ClearanceCurveSection: View {
    let curve: [MistakeClearanceEvent]

    private struct CurvePoint: Identifiable {
        let id: Int
        let clearance: Int
        let kind: MistakeClearanceEvent.Kind
    }

    private var points: [CurvePoint] {
        curve.enumerated().map { index, event in
            CurvePoint(id: index + 1, clearance: event.clearanceAfter ?? 0, kind: event.kind)
        }
    }

    private func color(for kind: MistakeClearanceEvent.Kind) -> Color {
        switch kind {
        case .pass: return .green
        case .fail: return .red
        case .queued, .removed: return .gray
        }
    }

    var body: some View {
        Section("Clearance over attempts") {
            if points.count < 2 {
                Text("Miss this melody and clear some re-asks to see its curve.")
                    .foregroundStyle(.secondary)
            } else {
                Chart(points) { point in
                    BarMark(
                        x: .value("Attempt", point.id),
                        y: .value("Clearance", point.clearance)
                    )
                    .foregroundStyle(color(for: point.kind))
                    .cornerRadius(2)
                }
                .chartXAxis(.hidden)
                .frame(height: 160)
                Text("Each bar is one attempt: the re-ask gap after it. Green climbed the ladder, red stepped back.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct AskingRow: View {
    let asking: CardAsking

    var body: some View {
        HStack {
            Image(systemName: asking.wasCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(asking.wasCorrect ? .green : .red)
            VStack(alignment: .leading, spacing: 2) {
                Text(asking.askedAt.formatted(date: .abbreviated, time: .shortened))
                Text(RelativeTime.ago(asking.askedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
