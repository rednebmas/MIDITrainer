import Combine
import Foundation

/// The time played in each lesson, for the Lessons tab, with what his other device has sent.
@MainActor
final class LessonPlayTotals: ObservableObject {
    @Published private(set) var byLesson: [String: LessonPlayTime] = [:]

    private let history: LessonHistoryRepository
    private let sync: LessonResultsSync
    private let refreshing = SharedRun()

    init(history: LessonHistoryRepository, sync: LessonResultsSync) {
        self.history = history
        self.sync = sync
    }

    static func live() -> LessonPlayTotals {
        let history = LessonHistoryRepository.live()
        return LessonPlayTotals(history: history, sync: LessonResultsSync(history: history))
    }

    var played: Double { byLesson.values.map(\.played).reduce(0, +) }

    func refresh() async {
        await refreshing.run { [weak self] in
            guard let self else { return }
            load()
            if await sync.sync() { load() }
        }
    }

    func load() {
        let stretches = (try? history.stretches()) ?? []
        byLesson = Dictionary(grouping: stretches, by: \.lessonId).mapValues { LessonPlayTime(results: $0) }
    }
}
