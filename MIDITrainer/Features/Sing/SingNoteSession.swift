import Foundation

/// Runs one prompt: sounds the reference (the target, or a harmony root), listens until the
/// target is held, and handles Replay and Skip. Through a speaker nothing is graded while
/// the piano sounds; with headphones a harmony root keeps sounding.
final class SingNoteSession {
    private let prompt: SingPrompt
    private let plan: SingTrialPlan
    private let holdSeconds: TimeInterval
    private let audio: SingAudio
    private let listener: SingNoteListener
    private let sleep: (TimeInterval) async -> Void
    private let onPhase: (SingModel.Phase) -> Void
    private var replayTask: Task<Void, Never>?
    private var sustainTask: Task<Void, Never>?

    init(
        prompt: SingPrompt, plan: SingTrialPlan, holdSeconds: TimeInterval, audio: SingAudio, listener: SingNoteListener,
        sleep: @escaping (TimeInterval) async -> Void, onPhase: @escaping (SingModel.Phase) -> Void
    ) {
        self.prompt = prompt
        self.plan = plan
        self.holdSeconds = holdSeconds
        self.audio = audio
        self.listener = listener
        self.sleep = sleep
        self.onPhase = onPhase
    }

    /// The attempt's outcome, or nil when cancelled.
    func run() async -> SingAttemptOutcome? {
        guard await presentReference() else { return nil }
        onPhase(.sing)
        sustainReference()
        let outcome = await listener.listen(target: prompt.target, holdSeconds: holdSeconds)
        replayTask?.cancel()
        sustainTask?.cancel()
        audio.stopReference()
        return outcome
    }

    func replay() {
        guard replayTask == nil else { return }
        guard plan.stopsReference else { return audio.playReference(midiNote: prompt.reference) }
        listener.pause()
        replayTask = Task { [weak self] in
            guard let self else { return }
            let presented = await presentReference()
            replayTask = nil
            guard presented else { return }
            onPhase(.sing)
            listener.resume()
        }
    }

    func skip() {
        listener.skip()
    }

    func cancel() {
        replayTask?.cancel()
        sustainTask?.cancel()
        listener.cancel()
    }

    private func sustainReference() {
        guard let interval = plan.restrikeSeconds else { return }
        sustainTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                await sleep(interval)
                guard !Task.isCancelled else { return }
                audio.playReference(midiNote: prompt.reference)
            }
        }
    }

    private func presentReference() async -> Bool {
        onPhase(.listenToPiano)
        audio.prepareToListen(for: prompt.target)
        audio.playReference(midiNote: prompt.reference)
        await sleep(plan.leadInSeconds)
        guard !Task.isCancelled else { return false }
        if plan.stopsReference {
            audio.stopReference()
            onPhase(.silence)
            await sleep(plan.silenceSeconds)
            guard !Task.isCancelled else { return false }
        }
        return true
    }
}
