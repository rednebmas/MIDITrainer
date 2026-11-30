import Foundation

/// Schedules the Learning melody source: the phrases of the songs in the learning deck.
///
/// Questions alternate between two lanes, so the deck keeps moving whatever is waiting:
/// - New: the next step of the first phrase in the deck whose next step hasn't been asked yet.
///   Passing a step makes the phrase's following step new, so a phrase is worked through
///   to the end while it is being passed.
/// - Waiting: a step that was missed, or a finished phrase up for review, once it has waited
///   out its gap; the most overdue first.
/// An empty lane gives its turn to the other. With nothing new and nothing due, the phrase
/// closest to due is asked.
nonisolated final class LearningScheduler: QuestionScheduler {
    private struct Card {
        let entry: LearningEntry
        let progress: LearningProgress
    }

    private let repository: LearningProgressRepository
    private let library: () -> LearningLibrary
    private let clearanceProvider: () -> Int
    private var progressByPhrase: [String: LearningProgress] = [:]
    private var lastWasNew = false

    init(
        repository: LearningProgressRepository,
        library: @escaping () -> LearningLibrary,
        clearance: @escaping () -> Int = { 3 }
    ) {
        self.repository = repository
        self.library = library
        self.clearanceProvider = clearance
        loadProgress()
    }

    private var cards: [Card] {
        library().entries.map { Card(entry: $0, progress: progress(for: $0.phrase.id)) }
    }

    private var waiting: [LearningProgress] {
        cards.map(\.progress).filter(\.isWaiting)
    }

    private func progress(for phraseId: String) -> LearningProgress {
        progressByPhrase[phraseId] ?? LearningProgress(phraseId: phraseId)
    }

    func nextQuestion(currentSettings: PracticeSettingsSnapshot) -> NextQuestion {
        guard let card = nextCard() else { return .fresh(seed: nil) }
        lastWasNew = !card.progress.isWaiting
        let step = card.progress.step(
            noteCount: card.entry.phrase.notes.count,
            maxLength: currentSettings.melodyLengthRange.upperBound
        )
        return .fresh(seed: LearningExcerpt(entry: card.entry, range: step).seed)
    }

    private func nextCard() -> Card? {
        let cards = cards
        let new = cards.first { !$0.progress.isWaiting }
        let due = cards.filter(\.progress.isDue).max {
            $0.progress.questionsWaited - $0.progress.gap < $1.progress.questionsWaited - $1.progress.gap
        }
        let closestToDue = cards.min { $0.progress.questionsUntilDue < $1.progress.questionsUntilDue }
        return (lastWasNew ? due ?? new : new ?? due) ?? closestToDue
    }

    func recordCompletion(seed: UInt64, settings: PracticeSettingsSnapshot, hadErrors: Bool, mistakeId: Int64?, sourceName: String?) {
        guard let excerpt = library().excerpt(for: seed) else { return }
        var progress = progress(for: excerpt.entry.phrase.id)
        progress.record(
            passed: !hadErrors,
            step: excerpt.range,
            noteCount: excerpt.entry.phrase.notes.count,
            unit: max(1, clearanceProvider())
        )
        guard (try? repository.recordAnswer(progress)) != nil else { return }
        for phraseId in progressByPhrase.keys {
            progressByPhrase[phraseId]?.questionsWaited += 1
        }
        progressByPhrase[progress.phraseId] = progress
    }

    var pendingCount: Int { waiting.count }

    var questionsUntilNextReask: Int? {
        waiting.map(\.questionsUntilDue).filter { $0 > 0 }.min()
    }

    var queueSnapshot: [QueuedMistake] { [] }

    func clearQueue() {
        guard (try? repository.deleteAll()) != nil else { return }
        progressByPhrase = [:]
    }

    func reload() {
        loadProgress()
    }

    private func loadProgress() {
        let stored = (try? repository.loadAll()) ?? []
        progressByPhrase = Dictionary(stored.map { ($0.phraseId, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
