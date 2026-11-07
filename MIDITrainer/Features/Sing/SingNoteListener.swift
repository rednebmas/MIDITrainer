import Foundation

/// Turns live pitch frames into one attempt's outcome: it feeds the recorder, keeps the
/// scrolling trace, and throttles the live readings.
final class SingNoteListener {
    private static let liveUpdateFrameInterval = 5

    let trace = SingPitchTrace()
    var onLive: ((SingModel.LiveReading) -> Void)?

    private var recorder: SungNoteRecorder?
    private var finished: CheckedContinuation<SingAttemptOutcome?, Never>?
    private var framesSinceUpdate = 0
    private var isPaused = false

    /// Resumes with the outcome, or nil when cancelled.
    func listen(target: Int, holdSeconds: TimeInterval) async -> SingAttemptOutcome? {
        framesSinceUpdate = 0
        isPaused = false
        return await withCheckedContinuation { continuation in
            finished = continuation
            recorder = SungNoteRecorder(targetMidi: target, holdSeconds: holdSeconds)
        }
    }

    func receive(_ frames: [PitchFrame]) {
        guard recorder != nil, !isPaused else { return }
        trace.append(frames, at: Date())
        for frame in frames {
            recorder?.append(frame)
            if case .finished(let outcome) = recorder?.status {
                return complete(with: outcome)
            }
        }
        framesSinceUpdate += frames.count
        if framesSinceUpdate >= Self.liveUpdateFrameInterval, let recorder {
            framesSinceUpdate = 0
            onLive?(SingModel.LiveReading(
                wobbleCents: WobbleMeter.liveWidth(recorder.frames),
                holdProgress: recorder.hold.progress,
                smoothedCents: recorder.hold.smoothedCents
            ))
        }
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

    private func complete(with outcome: SingAttemptOutcome?) {
        recorder = nil
        finished?.resume(returning: outcome)
        finished = nil
    }
}
