import Combine
import Foundation

final class SingModel: ObservableObject {
    static let resultSeconds = 2.0

    @Published var drill: SingDrill = .held
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var targetMidi: Int?
    @Published private(set) var liveWobbleCents: Double?
    @Published private(set) var lastResult: LastResult?
    @Published private(set) var progress: [SingDayProgress] = []
    @Published private(set) var notice: Notice?
    @Published private(set) var isRunning = false

    let settingsStore: SettingsStore

    private let audio: SingAudio
    private let repository: SingResultRepository
    private let sleep: (TimeInterval) async -> Void
    private var drillTask: Task<Void, Never>?
    private var audioActive = false
    private let listener = SingNoteListener()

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
        listener.onLiveWobble = { [weak self] in self?.liveWobbleCents = $0 }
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
            guard let grade = await runNote(target: target) else {
                if !Task.isCancelled { finish(notice: .noVoiceHeard) }
                return
            }
            guard !Task.isCancelled else { return }
            record(grade, target: target)
            await sleep(Self.resultSeconds)
        }
    }

    private func runNote(target: Int) async -> SungNoteGrade? {
        let plan = SingTrialPlan(drill: drill, outputIsHeadphones: audio.outputIsHeadphones)
        targetMidi = target
        liveWobbleCents = nil
        trace.reset()
        phase = .listenToPiano
        audio.playReference(midiNote: target)
        await sleep(plan.leadInSeconds)
        guard !Task.isCancelled else { return nil }
        if plan.stopsReference {
            audio.stopReference()
            phase = .silence
            await sleep(plan.silenceSeconds)
            guard !Task.isCancelled else { return nil }
        }
        let grade = await listen(target: target)
        audio.stopReference()
        return grade
    }

    private func listen(target: Int) async -> SungNoteGrade? {
        phase = .sing
        return await listener.listen(target: target)
    }

    private func record(_ grade: SungNoteGrade, target: Int) {
        try? repository.save(grade, drill: drill, targetMidi: target)
        refreshProgress()
        lastResult = LastResult(targetMidi: target, grade: grade)
        phase = .result
    }

    private func finish(notice: Notice?) {
        drillTask = nil
        isRunning = false
        listener.cancel()
        if audioActive {
            audio.stopReference()
            audio.end()
            audioActive = false
        }
        phase = .idle
        targetMidi = nil
        liveWobbleCents = nil
        trace.reset()
        self.notice = notice
    }
}
