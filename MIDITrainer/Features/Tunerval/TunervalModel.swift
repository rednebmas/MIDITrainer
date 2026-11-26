import Combine
import Foundation

/// Tunerval's game: hear a reference and a question note, then judge the question note flat, in tune, or sharp.
final class TunervalModel: ObservableObject {
    static let askDelay = 1.0
    static let correctPause = 0.75
    static let gapSeconds = 0.1
    static let silentLeadIn = 0.5
    static let spokenLeadOut = 0.5

    enum Phase: Equatable {
        case idle
        case preparing
        case answering
        case correct
        case missed
    }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var question: TunervalQuestion?
    @Published private(set) var givenAnswer: TunervalAnswer?
    @Published private(set) var scoreboard: TunervalScoreboard
    @Published private(set) var answersToday = 0
    @Published private(set) var goalDays = 0
    @Published private(set) var midiOutputName: String?

    let settingsStore: SettingsStore

    private let sine: TunervalTonePlayer
    private let midi: TunervalTonePlayer
    private let speaker: TunervalSpeaker
    private let repository: TunervalAnswerRepository
    private let sleep: (TimeInterval) async -> Void
    private let now: () -> Date
    private var generator = TunervalQuestionGenerator(seed: 0)
    private var questionTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?
    private var askedAt = Date()
    private var missedAnswerID: Int64?
    private var listensAfterMiss = 0
    private var cancellables: Set<AnyCancellable> = []

    init(
        settingsStore: SettingsStore, sine: TunervalTonePlayer, midi: TunervalTonePlayer, speaker: TunervalSpeaker,
        repository: TunervalAnswerRepository, outputName: AnyPublisher<String?, Never>,
        sleep: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) },
        now: @escaping () -> Date = Date.init
    ) {
        self.settingsStore = settingsStore
        self.sine = sine
        self.midi = midi
        self.speaker = speaker
        self.repository = repository
        self.sleep = sleep
        self.now = now
        scoreboard = TunervalScoreboard(outcomes: (try? repository.entries())?.map(\.outcome) ?? [])
        outputName.sink { [weak self] in self?.outputChanged(to: $0) }.store(in: &cancellables)
        refreshProgress()
    }

    var settings: TunervalSettings { settingsStore.tunerval }
    var usesMIDI: Bool { settings.sound == .midi && midiOutputName != nil }
    var currentScore: TunervalIntervalScore? { question.map { scoreboard[$0.interval] } }
    var goalProgress: Double { Double(answersToday) / Double(max(settings.dailyGoal, 1)) }

    func start(seed: UInt64 = UInt64.random(in: .min ... .max)) {
        guard phase == .idle else { return }
        generator = TunervalQuestionGenerator(seed: seed)
        refreshProgress()
        ask(delay: Self.askDelay)
    }

    func stop() {
        saveListens()
        questionTask?.cancel()
        playbackTask?.cancel()
        sine.silence()
        midi.silence()
        phase = .idle
        question = nil
        givenAnswer = nil
    }

    func answer(_ answer: TunervalAnswer) {
        switch phase {
        case .answering: grade(answer)
        case .missed: compare(answer)
        default: return
        }
    }

    func replay() {
        guard phase == .answering, let question else { return }
        playPair(question.reference, question.question)
    }

    func next() {
        guard phase == .missed else { return }
        saveListens()
        ask(delay: 0)
    }

    func setSound(_ sound: TunervalSound) {
        player.silence()
        settingsStore.tunerval.sound = sound
    }

    private var player: TunervalTonePlayer { usesMIDI ? midi : sine }

    private func ask(pause: TimeInterval = 0, delay: TimeInterval) {
        questionTask?.cancel()
        questionTask = Task { [weak self] in
            await self?.sleep(pause)
            guard !Task.isCancelled else { return }
            await self?.runQuestion(delay: delay)
        }
    }

    private func runQuestion(delay: TimeInterval) async {
        let question = generator.next(settings: settings, scoreboard: scoreboard)
        self.question = question
        givenAnswer = nil
        phase = .preparing
        await sleep(delay)
        guard !Task.isCancelled else { return }
        await sleep(leadIn(for: question))
        guard !Task.isCancelled else { return }
        askedAt = now()
        phase = .answering
        playPair(question.reference, question.question)
    }

    private func leadIn(for question: TunervalQuestion) -> TimeInterval {
        guard settings.speaksIntervals else { return Self.silentLeadIn }
        return speaker.say(.interval(question.interval)) + Self.spokenLeadOut
    }

    private func playPair(_ first: TunervalTone, _ second: TunervalTone) {
        playbackTask?.cancel()
        playbackTask = Task { [weak self] in
            self?.player.play(first)
            await self?.sleep(first.seconds + Self.gapSeconds)
            guard !Task.isCancelled else { return }
            self?.player.play(second)
        }
    }

    private func grade(_ answer: TunervalAnswer) {
        guard let question else { return }
        let isCorrect = answer == question.answer
        let id = save(answer, for: question)
        scoreboard.record(TunervalOutcome(interval: question.interval, isCorrect: isCorrect))
        givenAnswer = answer
        refreshProgress()
        if isCorrect {
            phase = .correct
            ask(pause: Self.correctPause, delay: Self.askDelay / 2)
        } else {
            missedAnswerID = id
            listensAfterMiss = 0
            phase = .missed
            if settings.speaksIntervals { speaker.say(.incorrect) }
        }
    }

    private func save(_ answer: TunervalAnswer, for question: TunervalQuestion) -> Int64? {
        let record = TunervalAnswerRecord(
            question: question, given: answer, secondsToAnswer: now().timeIntervalSince(askedAt),
            noteRange: settings.noteRange, sound: usesMIDI ? .midi : .sine, at: now()
        )
        return try? repository.save(record)
    }

    private func compare(_ answer: TunervalAnswer) {
        guard let question else { return }
        listensAfterMiss += 1
        playPair(question.reference, question.tone(for: answer))
    }

    private func saveListens() {
        guard let id = missedAnswerID else { return }
        try? repository.setListensAfterMiss(listensAfterMiss, forAnswer: id)
        missedAnswerID = nil
    }

    private func outputChanged(to name: String?) {
        if name == nil, midiOutputName != nil { midi.silence() }
        midiOutputName = name
    }

    func refreshProgress() {
        answersToday = (try? repository.entries(since: PracticeDay.startOfCurrentPracticeDay()).count) ?? 0
        goalDays = (try? repository.daysMeetingGoal(settings.dailyGoal)) ?? 0
    }
}
