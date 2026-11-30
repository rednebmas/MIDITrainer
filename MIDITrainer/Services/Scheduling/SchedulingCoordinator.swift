import Foundation
import Combine

/// Coordinates question scheduling, managing the active scheduler and mode switching.
///
/// Each melody source has its own queue. The Learning source always runs its own scheduler;
/// every other source runs the scheduler of the chosen mode over that source's queue.
nonisolated final class SchedulingCoordinator: ObservableObject {
    @Published private(set) var mode: SchedulerMode
    @Published private(set) var pendingCount: Int = 0
    @Published private(set) var questionsUntilNextReask: Int?
    @Published private(set) var queueSnapshot: [QueuedMistake] = []
    @Published private(set) var activeMistakeId: Int64?
    @Published private(set) var activeFragmentId: Int64?
    @Published private(set) var adaptiveSnapshot: AdaptiveDebugSnapshot?

    private let spacedScheduler: SpacedMistakeScheduler
    private let weaknessScheduler: WeaknessFocusedScheduler
    private let randomScheduler: RandomScheduler
    private let adaptiveScheduler: AdaptiveScheduler
    private let learningScheduler: LearningScheduler
    private let melodySource: () -> MelodySourceType?
    private let onModeChange: (SchedulerMode) -> Void

    init(
        initialMode: SchedulerMode,
        repository: MistakeQueueRepository,
        eventRepository: MistakeClearanceEventRepository? = nil,
        fragmentRepository: FragmentQueueRepository,
        statsRepository: StatsRepository,
        learningScheduler: LearningScheduler,
        melodySource: @escaping () -> MelodySourceType? = { nil },
        sequenceGenerator: SequenceGenerator = SequenceGenerator(),
        weaknessMatchExactSettings: @escaping () -> Bool = { false },
        spacedMistakeClearance: @escaping () -> Int = { 3 },
        adaptiveTargetAccuracy: @escaping () -> Double = { 0.70 },
        adaptiveResetSiblingsOnMiss: @escaping () -> Bool = { false },
        octaveMatters: @escaping () -> Bool = { true },
        onModeChange: @escaping (SchedulerMode) -> Void
    ) {
        self.mode = initialMode
        self.onModeChange = onModeChange
        self.learningScheduler = learningScheduler
        self.melodySource = melodySource
        self.spacedScheduler = SpacedMistakeScheduler(
            repository: repository,
            eventRepository: eventRepository,
            clearanceProvider: spacedMistakeClearance,
            melodySource: melodySource
        )
        self.weaknessScheduler = WeaknessFocusedScheduler(
            spacedScheduler: spacedScheduler,
            statsRepository: statsRepository,
            matchExactSettings: weaknessMatchExactSettings
        )
        self.randomScheduler = RandomScheduler()
        self.adaptiveScheduler = AdaptiveScheduler(
            mistakeRepository: repository,
            eventRepository: eventRepository,
            fragmentQueue: AdaptiveFragmentQueue(
                repository: fragmentRepository,
                octaveMatters: octaveMatters,
                resetSiblingsOnMiss: adaptiveResetSiblingsOnMiss,
                melodySource: melodySource
            ),
            statsRepository: statsRepository,
            seedPicker: DifficultyTargetedSeedPicker(generator: sequenceGenerator),
            targetAccuracy: adaptiveTargetAccuracy,
            clearance: spacedMistakeClearance,
            melodySource: melodySource
        )

        updatePublishedState()
    }

    private var isLearning: Bool { melodySource() == .learning }

    private var activeScheduler: QuestionScheduler {
        if isLearning { return learningScheduler }
        switch mode {
        case .spacedMistakes: return spacedScheduler
        case .weaknessFocused: return weaknessScheduler
        case .random: return randomScheduler
        case .adaptive: return adaptiveScheduler
        }
    }

    /// Switches to a new scheduling mode.
    func setMode(_ newMode: SchedulerMode) {
        guard newMode != mode else { return }
        mode = newMode
        activeScheduler.reload()
        activeMistakeId = nil
        activeFragmentId = nil

        onModeChange(newMode)
        updatePublishedState()
    }

    /// Returns the next question to present.
    func nextQuestion(currentSettings: PracticeSettingsSnapshot) -> NextQuestion {
        let result = activeScheduler.nextQuestion(currentSettings: currentSettings)
        switch result {
        case .fresh:
            activeMistakeId = nil
            activeFragmentId = nil
        case .reask(_, _, let mistakeId):
            activeMistakeId = mistakeId
            activeFragmentId = nil
        case .fragment(let drill):
            activeMistakeId = nil
            activeFragmentId = drill.fragmentId
        }
        updatePublishedState()
        return result
    }

    /// Records the completion of a sequence.
    /// `activeMistakeId` is intentionally not cleared here — the id represents the mistake
    /// associated with the currently displayed sequence, and it stays set until `nextQuestion`
    /// transitions to the next question (or defer/clearQueue/setMode explicitly reset it).
    func recordCompletion(_ report: CompletionReport) {
        if let adaptive = activeScheduler as? AdaptiveScheduler {
            adaptive.record(report)
        } else if let seed = report.seed {
            activeScheduler.recordCompletion(
                seed: seed,
                settings: report.settings,
                hadErrors: report.hadErrors,
                mistakeId: report.question.mistakeId,
                sourceName: report.sourceName
            )
        }
        updatePublishedState()
    }

    func recordCompletion(seed: UInt64, settings: PracticeSettingsSnapshot, hadErrors: Bool, mistakeId: Int64?, sourceName: String?) {
        recordCompletion(CompletionReport(
            seed: seed,
            settings: settings,
            hadErrors: hadErrors,
            question: mistakeId.map { .reask(mistakeId: $0) } ?? .fresh,
            sourceName: sourceName,
            notes: [],
            firstAttemptFailedIndices: []
        ))
    }
    
    /// Defers the currently active re-ask: resets its wait counter so it's no longer due.
    func deferCurrentMistake() {
        guard let id = activeMistakeId else { return }
        spacedScheduler.deferMistake(id: id)
        activeMistakeId = nil
        updatePublishedState()
    }

    /// Clears the current melody source's queue: its pending mistakes and fragments (the
    /// schedulers share tables), or the Learning source's progress.
    func clearQueue() {
        if isLearning {
            learningScheduler.clearQueue()
        } else {
            spacedScheduler.clearQueue()
            adaptiveScheduler.clearQueue()
        }
        activeMistakeId = nil
        activeFragmentId = nil
        updatePublishedState()
    }

    /// Re-reads the queues after a sync wrote another device's changes or the learning deck
    /// was replaced.
    func reloadFromStore() {
        spacedScheduler.reload()
        adaptiveScheduler.reload()
        learningScheduler.reload()
        updatePublishedState()
    }

    /// Switches to the queue of the melody source now in use. The source left behind keeps its
    /// queue.
    func melodySourceChanged() {
        activeMistakeId = nil
        activeFragmentId = nil
        reloadFromStore()
    }

    private func updatePublishedState() {
        pendingCount = activeScheduler.pendingCount
        questionsUntilNextReask = activeScheduler.questionsUntilNextReask
        queueSnapshot = activeScheduler.queueSnapshot
        adaptiveSnapshot = activeScheduler === adaptiveScheduler ? adaptiveScheduler.debugSnapshot : nil
    }
}
