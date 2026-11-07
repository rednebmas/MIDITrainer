import Combine
import Foundation

final class SingModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case listenToPiano
        case silence
        case sing
        case result
    }

    enum Notice: Equatable {
        case microphoneDenied
        case noVoiceHeard
        case audioFailed
    }

    struct LastResult: Equatable {
        let targetMidi: Int
        let grade: SungNoteGrade
    }

    static let resultSeconds = 2.0
    private static let liveMeterFrameInterval = 10

    @Published var drill: SingDrill = .held
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var targetMidi: Int?
    @Published private(set) var liveWobbleCents: Double?
    @Published private(set) var lastResult: LastResult?
    @Published private(set) var progress: [SingDayProgress] = []
    @Published private(set) var notice: Notice?
    @Published private(set) var isRunning = false

    let trace = SingPitchTrace()
    let settingsStore: SettingsStore

    private let audio: SingAudio
    private let repository: SingResultRepository
    private let sleep: (TimeInterval) async -> Void
    private var drillTask: Task<Void, Never>?
    private var audioActive = false
    private var recorder: SungNoteRecorder?
    private var recorderFinished: CheckedContinuation<SungNoteGrade?, Never>?
    private var framesSinceMeterUpdate = 0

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
        refreshProgress()
    }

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
                onFrames: { [weak self] in self?.receive($0) },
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
        framesSinceMeterUpdate = 0
        return await withCheckedContinuation { continuation in
            recorderFinished = continuation
            recorder = SungNoteRecorder(targetMidi: target)
        }
    }

    private func record(_ grade: SungNoteGrade, target: Int) {
        try? repository.save(grade, drill: drill, targetMidi: target)
        refreshProgress()
        lastResult = LastResult(targetMidi: target, grade: grade)
        phase = .result
    }

    private func receive(_ frames: [PitchFrame]) {
        guard recorder != nil else { return }
        trace.append(frames, at: Date())
        for frame in frames {
            recorder?.append(frame)
            if case .finished(let grade) = recorder?.status {
                return completeListening(with: grade)
            }
        }
        framesSinceMeterUpdate += frames.count
        if framesSinceMeterUpdate >= Self.liveMeterFrameInterval, let recorded = recorder?.frames {
            framesSinceMeterUpdate = 0
            liveWobbleCents = WobbleMeter.liveWidth(recorded)
        }
    }

    private func completeListening(with grade: SungNoteGrade?) {
        recorder = nil
        recorderFinished?.resume(returning: grade)
        recorderFinished = nil
    }

    private func finish(notice: Notice?) {
        drillTask = nil
        isRunning = false
        completeListening(with: nil)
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
