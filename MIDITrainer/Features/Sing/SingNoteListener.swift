import Combine
import Foundation

/// Turns live pitch frames into one attempt's outcome: it feeds the recorder, keeps the
/// scrolling trace, and throttles the live readings. While a MIDI keyboard sounds, frames are
/// drawn but never graded. While focused, a held note starts the attempt over instead of
/// ending it, and silence never ends it.
final class SingNoteListener {
    private static let liveUpdateFrameInterval = 5

    let trace = SingPitchTrace()
    var onLive: ((SingModel.LiveReading) -> Void)?
    var isFocused = false {
        didSet {
            guard isFocused != oldValue else { return }
            focusedHolds = 0
            restartAttempt()
            publishLive()
        }
    }

    private var recorder: SungNoteRecorder?
    private var finished: CheckedContinuation<SingAttemptOutcome?, Never>?
    private var framesSinceUpdate = 0
    private var isPaused = false
    private var focusedHolds = 0
    private var keyboard = KeyboardActivity()
    private var keysSuspended = false
    private var lastFrameTime: TimeInterval = 0
    private var keyboardSubscription: AnyCancellable?

    func observe(_ keyboardEvents: AnyPublisher<KeyboardEvent, Never>) {
        keyboardSubscription = keyboardEvents.receive(on: DispatchQueue.main).sink { [weak self] event in
            guard let self else { return }
            keyboard.apply(event, at: lastFrameTime)
            publishLive()
        }
    }

    /// Resumes with the outcome, or nil when cancelled.
    func listen(target: Int, holdSeconds: TimeInterval) async -> SingAttemptOutcome? {
        framesSinceUpdate = 0
        focusedHolds = 0
        isPaused = false
        return await withCheckedContinuation { continuation in
            finished = continuation
            recorder = SungNoteRecorder(targetMidi: target, holdSeconds: holdSeconds)
        }
    }

    func receive(_ frames: [PitchFrame]) {
        lastFrameTime = frames.last?.time ?? lastFrameTime
        guard recorder != nil, !isPaused else { return }
        trace.append(frames, keys: keyboard.soundingNotes, at: Date())
        for frame in frames {
            guard !suspendForKeys(at: frame.time) else { continue }
            recorder?.append(frame)
            if case .finished(let outcome) = recorder?.status {
                guard isFocused else { return complete(with: outcome) }
                if case .held = outcome { focusedHolds += 1 }
                restartAttempt()
            }
        }
        framesSinceUpdate += frames.count
        if framesSinceUpdate >= Self.liveUpdateFrameInterval { publishLive() }
    }

    /// Ignores frames while the reference sounds through the speaker.
    func pause() {
        isPaused = true
        onLive?(.none)
    }

    func resume() {
        isPaused = false
        recorder?.markGap()
    }

    func skip() {
        guard recorder != nil else { return }
        complete(with: .skipped)
    }

    func cancel() {
        complete(with: nil)
    }

    /// True while the keyboard's sound may be in the mic; entering that state drops any partial hold.
    private func suspendForKeys(at time: TimeInterval) -> Bool {
        let suspended = keyboard.suspendsGrading(at: time)
        if suspended && !keysSuspended { recorder?.markGap() }
        keysSuspended = suspended
        return suspended
    }

    private func publishLive() {
        framesSinceUpdate = 0
        guard let recorder else { return }
        onLive?(SingModel.LiveReading(
            wobbleCents: WobbleMeter.liveWidth(trace.frames),
            holdProgress: recorder.hold.progress,
            smoothedCents: recorder.hold.smoothedCents,
            keysDown: keyboard.suspendsGrading(at: lastFrameTime),
            focusedHolds: focusedHolds
        ))
    }

    /// A fresh attempt on the same note; the next frames refresh the hold bar right away.
    private func restartAttempt() {
        guard let current = recorder else { return }
        recorder = SungNoteRecorder(targetMidi: current.targetMidi, holdSeconds: current.hold.holdSeconds)
        framesSinceUpdate = Self.liveUpdateFrameInterval
    }

    private func complete(with outcome: SingAttemptOutcome?) {
        recorder = nil
        finished?.resume(returning: outcome)
        finished = nil
    }
}
