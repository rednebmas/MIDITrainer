import Combine
import Foundation

final class SingModel: ObservableObject {
    static let resultSeconds = 2.0

    @Published var drill: SingDrill = .held
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var targetMidi: Int?
    @Published private(set) var live = LiveReading.none
    @Published private(set) var lastResult: LastResult?
    @Published private(set) var progress: [SingDayProgress] = []
    @Published private(set) var notice: Notice?
    @Published private(set) var isRunning = false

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

    func replay() {
        currentNote?.replay()
    }

    func skip() {
        currentNote?.skip()
    }

    func refreshProgress() {
        progress = (try? repository.dailyProgress()) ?? []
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
            rng: SeededGenerator(seed: seed)
        )
        while !Task.isCancelled {
            let target = sequence.next()
            guard let outcome = await runNote(target: target), !Task.isCancelled else { return }
            switch outcome {
            case .silent: return finish(notice: .noVoiceHeard)
            case .held(let grade, let seconds): record(target: target, grade: grade, secondsToHold: seconds)
            case .skipped: record(target: target, grade: nil, secondsToHold: nil)
            }
            await sleep(Self.resultSeconds)
        }
    }

    private func runNote(target: Int) async -> SingAttemptOutcome? {
        targetMidi = target
        live = .none
        trace.reset()
        let note = SingNoteSession(
            target: target,
            plan: SingTrialPlan(drill: drill, outputIsHeadphones: audio.outputIsHeadphones),
            holdSeconds: settingsStore.singingHoldSeconds,
            audio: audio, listener: listener, sleep: sleep,
            onPhase: { [weak self] in self?.phase = $0 }
        )
        currentNote = note
        defer { currentNote = nil }
        return await note.run()
    }

    private func record(target: Int, grade: SungNoteGrade?, secondsToHold: TimeInterval?) {
        if let grade, let secondsToHold {
            try? repository.save(grade, secondsToHold: secondsToHold, drill: drill, targetMidi: target)
        } else {
            try? repository.saveSkip(drill: drill, targetMidi: target)
            live = .none
        }
        refreshProgress()
        lastResult = LastResult(targetMidi: target, grade: grade, secondsToHold: secondsToHold)
        phase = .result
    }

    private func finish(notice: Notice?) {
        drillTask = nil
        isRunning = false
        currentNote?.cancel()
        listener.cancel()
        if audioActive {
            audio.stopReference()
            audio.end()
            audioActive = false
        }
        phase = .idle
        targetMidi = nil
        live = .none
        trace.reset()
        self.notice = notice
    }
}
