import Foundation

/// A scheduler that reinforces incorrect sequences by re-asking them after spaced intervals.
///
/// Behavior:
/// - When a sequence is answered incorrectly, it's added to the queue with `currentClearance = clearance`.
/// - After finishing an incorrect sequence, a fresh question is always asked next.
/// - After the required number of fresh questions, the mistake is re-asked.
/// - If answered correctly on re-ask, `currentClearance` grows by `clearance` for another round —
///   mistakes never clear; the ladder climbs indefinitely.
/// - If answered incorrectly on re-ask, `currentClearance` steps back by `clearance` (floor at base)
///   and the failure count grows.
nonisolated final class SpacedMistakeScheduler: QuestionScheduler {
    private let repository: MistakeQueueRepository
    private let eventRepository: MistakeClearanceEventRepository?
    private let clearanceProvider: () -> Int
    private let melodySource: () -> MelodySourceType?
    private var queue: [QueuedMistake] = []

    /// `melodySource` names the melody source whose queue this scheduler works on; nil means
    /// every source's.
    init(
        repository: MistakeQueueRepository,
        eventRepository: MistakeClearanceEventRepository? = nil,
        clearanceProvider: @escaping () -> Int = { 3 },
        melodySource: @escaping () -> MelodySourceType? = { nil }
    ) {
        self.repository = repository
        self.eventRepository = eventRepository
        self.clearanceProvider = clearanceProvider
        self.melodySource = melodySource
        loadQueue()
    }

    private var clearance: Int {
        max(1, clearanceProvider())
    }

    private func tryOrLog(_ work: () throws -> Void) {
        do { try work() } catch { /* log and continue */ }
    }

    private func loadQueue() {
        queue = (try? repository.loadAll(source: melodySource())) ?? []
    }

    func reload() {
        loadQueue()
    }

    func nextQuestion(currentSettings: PracticeSettingsSnapshot) -> NextQuestion {
        // Find the first due mistake (FIFO order, already sorted by queuedAt)
        if let dueIndex = queue.firstIndex(where: { $0.isDue }) {
            let mistake = queue[dueIndex]
            // Use currentSettings so the mistake transposes to the current key
            // The seed determines the phrase (interval pattern), settings determine the key
            return .reask(seed: mistake.seed, settings: currentSettings, mistakeId: mistake.id)
        }

        // No due mistakes, return fresh
        return .fresh(seed: nil)
    }

    func recordCompletion(seed: UInt64, settings: PracticeSettingsSnapshot, hadErrors: Bool, mistakeId: Int64?, sourceName: String?) {
        if let mistakeId = mistakeId {
            incrementCounters(excluding: mistakeId)
            handleReaskCompletion(mistakeId: mistakeId, hadErrors: hadErrors)
        } else {
            incrementCounters()
            handleFreshCompletion(seed: seed, settings: settings, hadErrors: hadErrors, sourceName: sourceName)
        }
    }

    private func incrementCounters(excluding excludedId: Int64? = nil) {
        tryOrLog {
            try repository.incrementAllCounters(excluding: excludedId)
            for i in queue.indices where queue[i].id != excludedId {
                queue[i].questionsWaited += 1
            }
        }
    }

    private func handleFreshCompletion(seed: UInt64, settings: PracticeSettingsSnapshot, hadErrors: Bool, sourceName: String?) {
        guard hadErrors else { return }
        tryOrLog {
            let mistake = try repository.insert(seed: seed, settings: settings, sourceName: sourceName, clearance: clearance)
            queue.append(mistake)
            logEvent(kind: .queued, mistake: mistake)
        }
    }

    private func handleReaskCompletion(mistakeId: Int64, hadErrors: Bool) {
        guard let index = queue.firstIndex(where: { $0.id == mistakeId }) else { return }

        var mistake = queue[index]
        mistake.questionsWaited = 0
        if hadErrors {
            mistake.totalFailures = (mistake.totalFailures ?? 1) + 1
            mistake.currentClearance = ClearanceLadder.failed(current: mistake.currentClearance, unit: clearance)
        } else {
            mistake.currentClearance = ClearanceLadder.passed(current: mistake.currentClearance, unit: clearance)
        }
        queue[index] = mistake
        persist(mistake)
        logEvent(kind: hadErrors ? .fail : .pass, mistake: mistake)
    }

    private func logEvent(kind: MistakeClearanceEvent.Kind, mistake: QueuedMistake) {
        tryOrLog {
            try eventRepository?.record(MistakeClearanceEvent(
                mistakeId: mistake.id,
                seed: mistake.seed,
                at: Date(),
                kind: kind,
                clearanceAfter: mistake.currentClearance,
                clearanceUnit: clearance,
                backfilled: false
            ))
        }
    }

    private func persist(_ mistake: QueuedMistake) {
        tryOrLog {
            try repository.update(
                id: mistake.id,
                currentClearance: mistake.currentClearance,
                clearanceUnit: clearance,
                totalFailures: mistake.totalFailures,
                questionsWaited: mistake.questionsWaited
            )
        }
    }

    var pendingCount: Int {
        queue.count
    }

    var questionsUntilNextReask: Int? {
        // Find the minimum remaining questions until any mistake is due
        let remaining = queue.compactMap { mistake -> Int? in
            let remaining = mistake.currentClearance - mistake.questionsWaited
            return remaining > 0 ? remaining : nil
        }
        return remaining.min()
    }

    var queueSnapshot: [QueuedMistake] {
        queue
    }

    /// Resets questionsWaited for a due mistake so it must wait its full clearance gap again.
    func deferMistake(id: Int64) {
        guard let index = queue.firstIndex(where: { $0.id == id }) else { return }
        queue[index].questionsWaited = 0
        persist(queue[index])
    }

    func clearQueue() {
        tryOrLog {
            try repository.deleteAll(source: melodySource())
            queue.removeAll()
        }
    }
}
