import Combine
import Foundation

final class SingModel: ObservableObject {
    static let resultSeconds = 2.0

    @Published var drill: SingDrill = .random
    @Published var harmony = HarmonyOptions()
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var prompt: SingPrompt?
    @Published private(set) var live = LiveReading.none
    @Published private(set) var lastResult: LastResult?
    @Published private(set) var progress: [SingDayProgress] = []
    @Published private(set) var intervalStats: [HarmonyIntervalStats] = []
    @Published private(set) var notice: Notice?
    @Published private(set) var isRunning = false
    @Published private(set) var isFocused = false {
        didSet { listener.isFocused = isFocused }
    }
    @Published private(set) var focusedHolds = 0

    let settingsStore: SettingsStore

    private let audio: SingAudio
    private let repository: SingResultRepository
    private let sleep: (TimeInterval) async -> Void
    private let listener = SingNoteListener()
    private var drillTask: Task<Void, Never>?
    private var currentNote: SingNoteSession?
    private var audioActive = false

    init(
        settingsStore: SettingsStore,
        audio: SingAudio,
        repository: SingResultRepository,
        sleep: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) {
        self.settingsStore = settingsStore
        self.audio = audio
        self.repository = repository
        self.sleep = sleep
        listener.onLive = { [weak self] in self?.live = $0 }
        listener.onFocusedHold = { [weak self] in self?.focusedHolds += 1 }
        refreshProgress()
    }

    var trace: SingPitchTrace { listener.trace }

    func start(seed: UInt64 = UInt64.random(in: .min ... .max)) {
        guard drillTask == nil else { return }
        notice = nil
        isRunning = true
        drillTask = Task { [weak self] in await self?.run(seed: seed) }
    }

    func stop() {
        drillTask?.cancel()
        finish(notice: nil)
    }

    func replay() { currentNote?.replay() }
    func skip() { currentNote?.skip() }

    /// Focus repeats the current note without advancing or saving; turning it off starts a
    /// fresh, graded attempt on the same note.
    func toggleFocus() {
        guard isRunning else { return }
        isFocused.toggle()
        focusedHolds = 0
    }

    func refreshProgress() {
        progress = (try? repository.dailyProgress()) ?? []
        intervalStats = (try? repository.harmonyIntervalStats()) ?? []
    }

    private func run(seed: UInt64) async {
        let permitted = await audio.requestPermission()
        guard !Task.isCancelled else { return }
        guard permitted else { return finish(notice: .microphoneDenied) }
        do {
            try audio.begin(
                onFrames: { [weak self] in self?.listener.receive($0) },
                onInterrupted: { [weak self] in self?.stop() }
            )
            audioActive = true
        } catch {
            return finish(notice: .audioFailed)
        }
        await runNotes(seed: seed)
    }

    private func runNotes(seed: UInt64) async {
        let settings = settingsStore.settings
        var sequence = SingDrillSequence(
            drill: drill,
            range: settingsStore.singingRange,
            scale: Scale(key: settings.key, type: settings.scaleType),
            harmony: harmony,
            rng: SeededGenerator(seed: seed)
        )
        while !Task.isCancelled {
            let prompt = sequence.next()
            guard let outcome = await run(prompt), !Task.isCancelled else { return }
            guard outcome != .silent else { return finish(notice: .noVoiceHeard) }
            record(outcome, prompt: prompt)
            await sleep(Self.resultSeconds)
        }
    }

    private func run(_ prompt: SingPrompt) async -> SingAttemptOutcome? {
        self.prompt = prompt
        focusedHolds = 0
        live = .none
        trace.reset()
        let note = SingNoteSession(
            prompt: prompt,
            plan: SingTrialPlan(outputIsHeadphones: audio.outputIsHeadphones, drill: drill),
            holdSeconds: settingsStore.singingHoldSeconds,
            audio: audio, listener: listener, sleep: sleep,
            onPhase: { [weak self] in self?.phase = $0 }
        )
        currentNote = note
        defer { currentNote = nil }
        return await note.run()
    }

    private func record(_ outcome: SingAttemptOutcome, prompt: SingPrompt) {
        try? repository.save(outcome, prompt: prompt, drill: drill)
        if outcome == .skipped { live = .none }
        refreshProgress()
        lastResult = LastResult(prompt: prompt, outcome: outcome)
        phase = .result
    }

    private func finish(notice: Notice?) {
        drillTask = nil
        isRunning = false
        isFocused = false
        currentNote?.cancel()
        listener.cancel()
        if audioActive {
            audio.stopReference()
            audio.end()
            audioActive = false
        }
        phase = .idle
        prompt = nil
        live = .none
        trace.reset()
        self.notice = notice
    }
}
