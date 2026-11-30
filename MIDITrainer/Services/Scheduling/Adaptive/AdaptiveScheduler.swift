import Foundation

struct AdaptiveDebugSnapshot {
    let dialValue: Double
    let targetAccuracy: Double
    let rollingAccuracy: Double?
    let fragments: [QueuedFragment]
    let gatedParentIds: Set<Int64>
}

/// Keeps practice near the user's target accuracy and remediates failures
/// with 2-note fragment drills instead of grinding full melodies.
///
/// Every open fragment drill and every due melody rescue is a due card;
/// each question draws uniformly at random from that pool (never the same
/// card twice in a row while others are due). A melody is not due while its
/// fragments are open, and fresh melodies — generated at the difficulty
/// dial — appear only when the pool is empty. Melodies never clear: each
/// passed rescue widens the gap by one clearance unit indefinitely, with
/// fragment drills remediating the underlying interval between attempts.
nonisolated final class AdaptiveScheduler: QuestionScheduler {
    private let mistakeRepository: MistakeQueueRepository
    private let eventRepository: MistakeClearanceEventRepository?
    private let fragmentQueue: AdaptiveFragmentQueue
    private let statsRepository: StatsRepository
    private let seedPicker: DifficultyTargetedSeedPicker
    private let extractor = FragmentExtractor()
    private let targetAccuracy: () -> Double
    private let clearanceProvider: () -> Int
    private let melodySource: () -> MelodySourceType?
    private let dial: DifficultyDial
    private var rng: any RandomNumberGenerator
    private var melodyQueue: [QueuedMistake] = []
    private var lastAskedCard: AskedCard?

    private enum DueCard {
        case fragment(QueuedFragment)
        case melody(QueuedMistake)
    }

    private enum AskedCard: Equatable {
        case fragment(FragmentIdentity)
        case melody(Int64)
    }

    init(
        mistakeRepository: MistakeQueueRepository,
        eventRepository: MistakeClearanceEventRepository? = nil,
        fragmentQueue: AdaptiveFragmentQueue,
        statsRepository: StatsRepository,
        seedPicker: DifficultyTargetedSeedPicker = DifficultyTargetedSeedPicker(),
        targetAccuracy: @escaping () -> Double,
        clearance: @escaping () -> Int = { 3 },
        melodySource: @escaping () -> MelodySourceType? = { nil },
        rng: any RandomNumberGenerator = SystemRandomNumberGenerator()
    ) {
        self.mistakeRepository = mistakeRepository
        self.eventRepository = eventRepository
        self.fragmentQueue = fragmentQueue
        self.statsRepository = statsRepository
        self.seedPicker = seedPicker
        self.targetAccuracy = targetAccuracy
        self.clearanceProvider = clearance
        self.melodySource = melodySource
        self.rng = rng
        let warmStart = (try? statsRepository.recentFirstGuessResults(
            filter: .allKeys, limit: AdaptiveTuning.rollingWindowSize
        )) ?? []
        self.dial = DifficultyDial(target: targetAccuracy, seedResults: warmStart)
        self.melodyQueue = []
        self.melodyQueue = loadMelodyQueue()
    }

    private func loadMelodyQueue() -> [QueuedMistake] {
        (try? mistakeRepository.loadAll(source: melodySource())) ?? []
    }

    private var clearance: Int { max(1, clearanceProvider()) }

    // MARK: - QuestionScheduler

    func nextQuestion(currentSettings: PracticeSettingsSnapshot) -> NextQuestion {
        while let card = pickDueCard() {
            switch card {
            case .fragment(let fragment):
                if let drill = resolveDrill(fragment, settings: currentSettings) {
                    lastAskedCard = .fragment(fragmentQueue.identity(of: fragment))
                    return .fragment(drill)
                }
                fragmentQueue.remove(id: fragment.id)
            case .melody(let mistake):
                lastAskedCard = .melody(mistake.id)
                return .reask(seed: mistake.seed, settings: currentSettings, mistakeId: mistake.id)
            }
        }
        return freshQuestion(settings: currentSettings)
    }

    /// Uniform pick across all due cards. The just-asked card is excluded
    /// unless it's the only one due; identities and mistake ids are unique
    /// within the pool, so the exclusion removes at most one entry.
    private func pickDueCard() -> DueCard? {
        var pool: [DueCard] = fragmentQueue.identityRepresentatives.map { .fragment($0) }
            + melodyQueue.filter { isRescueDue($0) }.map { .melody($0) }
        if pool.count > 1, let last = lastAskedCard {
            pool.removeAll { asked($0) == last }
        }
        return pool.randomElement(using: &rng)
    }

    private func asked(_ card: DueCard) -> AskedCard {
        switch card {
        case .fragment(let fragment): return .fragment(fragmentQueue.identity(of: fragment))
        case .melody(let mistake): return .melody(mistake.id)
        }
    }

    func record(_ report: CompletionReport) {
        incrementMelodyCounters(excluding: report.question.mistakeId)
        dial.record(noteResults: report.firstGuessResults)

        switch report.question {
        case .fresh:
            handleFreshCompletion(report)
        case .reask(let mistakeId):
            handleRescueCompletion(mistakeId: mistakeId, report: report)
        case .fragment(let fragmentId):
            let cleared = fragmentQueue.recordResult(fragmentId: fragmentId, passed: !report.hadErrors)
            for parentId in cleared {
                armRescue(parentId: parentId)
            }
        }
    }

    func recordCompletion(seed: UInt64, settings: PracticeSettingsSnapshot, hadErrors: Bool, mistakeId: Int64?, sourceName: String?) {
        record(CompletionReport(
            seed: seed,
            settings: settings,
            hadErrors: hadErrors,
            question: mistakeId.map { .reask(mistakeId: $0) } ?? .fresh,
            sourceName: sourceName,
            notes: [],
            firstAttemptFailedIndices: []
        ))
    }

    var pendingCount: Int {
        melodyQueue.count + fragmentQueue.fragments.count
    }

    var questionsUntilNextReask: Int? {
        let remaining = melodyQueue
            .filter { fragmentQueue.fragmentCount(forParent: $0.id) == 0 }
            .map { $0.currentClearance - $0.questionsWaited }
            .filter { $0 > 0 }
        return remaining.min()
    }

    var queueSnapshot: [QueuedMistake] {
        melodyQueue
    }

    func clearQueue() {
        try? mistakeRepository.deleteAll(source: melodySource())
        melodyQueue = []
        fragmentQueue.clear()
        lastAskedCard = nil
    }

    func reload() {
        melodyQueue = loadMelodyQueue()
        fragmentQueue.reload()
        lastAskedCard = nil
    }

    var debugSnapshot: AdaptiveDebugSnapshot {
        AdaptiveDebugSnapshot(
            dialValue: dial.value,
            targetAccuracy: targetAccuracy(),
            rollingAccuracy: dial.rollingAccuracy,
            fragments: fragmentQueue.fragments,
            gatedParentIds: Set(fragmentQueue.fragments.compactMap(\.parentMistakeId))
        )
    }

    // MARK: - Question selection

    private func isRescueDue(_ mistake: QueuedMistake) -> Bool {
        mistake.isDue && fragmentQueue.fragmentCount(forParent: mistake.id) == 0
    }

    private func freshQuestion(settings: PracticeSettingsSnapshot) -> NextQuestion {
        let predictor = MelodyAccuracyPredictor(stats: intervalStats())
        let seed = seedPicker.pickSeed(
            settings: settings,
            dial: dial.value,
            predictor: predictor,
            masterSeed: UInt64.random(in: .min ... .max)
        )
        return .fresh(seed: seed)
    }

    private func intervalStats() -> FirstGuessIntervalStats {
        let empty = FirstGuessIntervalStats(intervals: [], start: nil)
        let since = Date().addingTimeInterval(-AdaptiveTuning.statsRecencyDays * 86400)
        let recent = (try? statsRepository.firstGuessAccuracyByInterval(filter: .allKeys, since: since)) ?? empty
        if recent.totalAttempts >= AdaptiveTuning.minRecentAttempts {
            return recent
        }
        return (try? statsRepository.firstGuessAccuracyByInterval(filter: .allKeys, since: nil)) ?? recent
    }

    /// Renders a fragment's degree/octave pair in the current key, shifting
    /// whole octaves if needed to fit the allowed range.
    private func resolveDrill(_ fragment: QueuedFragment, settings: PracticeSettingsSnapshot) -> FragmentDrill? {
        let scale = Scale(key: settings.key, type: settings.scaleType)
        let octaves = settings.allowedOctaves.isEmpty ? [4] : settings.allowedOctaves
        let nearest = octaves.min {
            abs($0 - fragment.fromOctave) < abs($1 - fragment.fromOctave)
        } ?? fragment.fromOctave
        let delta = nearest - fragment.fromOctave
        guard let from = scale.midiNoteNumber(for: fragment.fromDegree, octave: fragment.fromOctave + delta),
              let to = scale.midiNoteNumber(for: fragment.toDegree, octave: fragment.toOctave + delta) else {
            return nil
        }
        var label = "Interval drill"
        if let source = fragment.sourceName {
            label += " from \(source)"
        }
        return FragmentDrill(fragmentId: fragment.id, midiNotes: [from, to], label: label)
    }

    // MARK: - Completion handling

    private func handleFreshCompletion(_ report: CompletionReport) {
        guard report.hadErrors, let seed = report.seed else { return }
        guard let mistake = try? mistakeRepository.insert(
            seed: seed,
            settings: report.settings,
            sourceName: report.sourceName,
            clearance: clearance
        ) else { return }
        melodyQueue.append(mistake)
        logEvent(kind: .queued, mistake: mistake)
        queueFragments(from: report, parentMistakeId: mistake.id)
    }

    /// Success climbs the spaced-repetition ladder forever: each pass widens
    /// the gap by one clearance unit and the melody stays queued. Failure
    /// steps the ladder back one rung (floor at base) and additionally
    /// re-gates the melody behind fragment drills.
    private func handleRescueCompletion(mistakeId: Int64, report: CompletionReport) {
        guard let index = melodyQueue.firstIndex(where: { $0.id == mistakeId }) else { return }
        melodyQueue[index].questionsWaited = 0
        if report.hadErrors {
            melodyQueue[index].totalFailures = (melodyQueue[index].totalFailures ?? 1) + 1
            melodyQueue[index].currentClearance = ClearanceLadder.failed(
                current: melodyQueue[index].currentClearance, unit: clearance
            )
            persist(melodyQueue[index])
            logEvent(kind: .fail, mistake: melodyQueue[index])
            queueFragments(from: report, parentMistakeId: mistakeId)
        } else {
            melodyQueue[index].currentClearance = ClearanceLadder.passed(
                current: melodyQueue[index].currentClearance, unit: clearance
            )
            persist(melodyQueue[index])
            logEvent(kind: .pass, mistake: melodyQueue[index])
        }
    }

    private func queueFragments(from report: CompletionReport, parentMistakeId: Int64) {
        let scale = Scale(key: report.settings.key, type: report.settings.scaleType)
        let extracted = extractor.extract(
            notes: report.notes,
            failedIndices: report.firstAttemptFailedIndices,
            scale: scale
        )
        fragmentQueue.enqueue(extracted, parentMistakeId: parentMistakeId, sourceName: report.sourceName)
    }

    private func armRescue(parentId: Int64) {
        guard let index = melodyQueue.firstIndex(where: { $0.id == parentId }) else { return }
        melodyQueue[index].questionsWaited = 0
        persist(melodyQueue[index])
    }

    private func incrementMelodyCounters(excluding excludedId: Int64?) {
        try? mistakeRepository.incrementAllCounters(excluding: excludedId)
        for index in melodyQueue.indices where melodyQueue[index].id != excludedId {
            melodyQueue[index].questionsWaited += 1
        }
    }

    private func logEvent(kind: MistakeClearanceEvent.Kind, mistake: QueuedMistake) {
        try? eventRepository?.record(MistakeClearanceEvent(
            mistakeId: mistake.id,
            seed: mistake.seed,
            at: Date(),
            kind: kind,
            clearanceAfter: mistake.currentClearance,
            clearanceUnit: clearance,
            backfilled: false
        ))
    }

    private func persist(_ mistake: QueuedMistake) {
        try? mistakeRepository.update(
            id: mistake.id,
            currentClearance: mistake.currentClearance,
            clearanceUnit: clearance,
            totalFailures: mistake.totalFailures,
            questionsWaited: mistake.questionsWaited
        )
    }
}
