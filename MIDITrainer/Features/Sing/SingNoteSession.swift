import Foundation

/// Runs one target note: sounds the reference, listens until the note is held, and handles
/// Replay and Skip. Through a speaker nothing is graded while the piano sounds.
final class SingNoteSession {
    private let target: Int
    private let plan: SingTrialPlan
    private let holdSeconds: TimeInterval
    private let audio: SingAudio
    private let listener: SingNoteListener
    private let sleep: (TimeInterval) async -> Void
    private let onPhase: (SingModel.Phase) -> Void
    private var replayTask: Task<Void, Never>?

    init(
        target: Int, plan: SingTrialPlan, holdSeconds: TimeInterval, audio: SingAudio, listener: SingNoteListener,
        sleep: @escaping (TimeInterval) async -> Void, onPhase: @escaping (SingModel.Phase) -> Void
    ) {
        self.target = target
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
        let outcome = await listener.listen(target: target, holdSeconds: holdSeconds)
        replayTask?.cancel()
        audio.stopReference()
        return outcome
    }

    func replay() {
        guard replayTask == nil else { return }
        guard plan.stopsReference else { return audio.playReference(midiNote: target) }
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
        listener.cancel()
    }

    private func presentReference() async -> Bool {
        onPhase(.listenToPiano)
        audio.playReference(midiNote: target)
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
