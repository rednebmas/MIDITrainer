import Combine
import Foundation

/// Tunerval answers for the Stats tab: a chart series for one interval or the all-interval average.
final class TunervalHistoryModel: ObservableObject {
    @Published var interval: Int? { didSet { rebuild() } }
    @Published var range = TunervalHistoryRange.week { didSet { rebuild() } }
    @Published private(set) var points: [TunervalHistoryPoint] = []
    @Published private(set) var scoreboard = TunervalScoreboard()

    private let repository: TunervalAnswerRepository?
    private var entries: [TunervalHistoryEntry] = []

    init(repository: TunervalAnswerRepository? = (try? Database()).map(TunervalAnswerRepository.init)) {
        self.repository = repository
    }

    var intervals: [Int] { TunervalSettings.intervalChoices.filter(scoreboard.intervals.contains) }
    var isAverage: Bool { interval == nil }

    func refresh() {
        entries = (try? repository?.entries()) ?? []
        scoreboard = TunervalScoreboard(outcomes: entries.map(\.outcome))
        rebuild()
    }

    private func rebuild() {
        let start = range.start()
        points = TunervalHistory.series(entries.filter { $0.at >= start }, interval: interval)
    }
}
