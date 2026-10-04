import Combine
import Foundation

final class StatsModel: ObservableObject {
    enum Scope: String, CaseIterable {
        case allKeys = "All Keys"
        case currentKey = "Current Key"
    }

    @Published var degreeBuckets: [StatBucket] = []
    @Published var intervalBuckets: [StatBucket] = []
    @Published var noteIndexBuckets: [StatBucket] = []
    @Published var resetError: String?
    @Published var firstTryAccuracy: FirstTryAccuracy?
    @Published var practiceDayStreak: Int?
    @Published var dailyProgress: [DailyProgressPoint] = []
    @Published var progressSummary: ProgressSummary?
    @Published var queueStrength: QueueStrength?
    @Published var queueStrengthTrend: [DailyQueueStrengthPoint] = []
    @Published var recoveryStats: RecoveryStats?
    @Published var recoveryTrend: [TrendPoint] = []
    @Published var recoveryDistribution: [StatBucket] = []
    @Published var scope: Scope = .allKeys {
        didSet {
            refresh()
        }
    }

    private let statsRepository: StatsRepository
    private let historyRepository: HistoryRepository
    private let clearanceEventRepository: MistakeClearanceEventRepository
    private var currentSettings: PracticeSettingsSnapshot
    private let queue = DispatchQueue(label: "com.sambender.miditrainer.stats", qos: .userInitiated)

    init(currentSettings: PracticeSettingsSnapshot = PracticeSettingsSnapshot()) {
        self.currentSettings = currentSettings

        let database: Database
        do {
            database = try Database()
        } catch {
            fatalError("Failed to open database: \(error)")
        }

        self.statsRepository = StatsRepository(db: database)
        self.historyRepository = HistoryRepository(db: database)
        self.clearanceEventRepository = MistakeClearanceEventRepository(db: database)
        refresh()
    }

    func refresh() {
        queue.async { [weak self] in
            guard let self else { return }
            let filter = self.scope == .allKeys ? StatsFilter.allKeys : StatsFilter.key(self.currentSettings.key, self.currentSettings.scaleType)
            let degrees = (try? self.statsRepository.mistakeRateByDegree(filter: filter)) ?? []
            let intervals = (try? self.statsRepository.mistakeRateByInterval(filter: filter)) ?? []
            let noteIndexes = (try? self.statsRepository.mistakeRateByNoteIndex(filter: filter)) ?? []
            let firstTry = try? self.statsRepository.firstTryAccuracy(for: self.currentSettings, limit: 20)
            let streak = (try? self.statsRepository.practiceDays()).map { PracticeDay.streak(playedDays: $0) }
            let strength = try? self.statsRepository.queueStrength()
            let strengthTrend = QueueStrengthHistory.dailyPoints(
                events: (try? self.clearanceEventRepository.loadAll()) ?? []
            )
            let daily = (try? self.statsRepository.dailyProgress()) ?? []
            let recovery = try? self.statsRepository.recoveryStats(filter: filter)
            let trend = (try? self.statsRepository.recoveryTrend(filter: filter)) ?? []
            let distribution = (try? self.statsRepository.recoveryDistribution(filter: filter)) ?? []

            DispatchQueue.main.async {
                self.degreeBuckets = degrees
                self.intervalBuckets = intervals
                self.noteIndexBuckets = noteIndexes
                self.firstTryAccuracy = firstTry
                self.practiceDayStreak = streak
                self.dailyProgress = daily
                self.progressSummary = daily.isEmpty ? nil : ProgressSummary(dailyProgress: daily)
                self.queueStrength = strength
                self.queueStrengthTrend = strengthTrend
                self.recoveryStats = recovery
                self.recoveryTrend = trend
                self.recoveryDistribution = distribution
            }
        }
    }

    func resetHistory() {
        queue.async { [weak self] in
            guard let self else { return }
            do {
                try self.historyRepository.resetHistory()
                DispatchQueue.main.async {
                    self.resetError = nil
                    self.refresh()
                }
            } catch {
                DispatchQueue.main.async {
                    self.resetError = "Reset failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func updateCurrentSettings(_ settings: PracticeSettingsSnapshot) {
        currentSettings = settings
        if scope == .currentKey {
            refresh()
        }
    }
}
