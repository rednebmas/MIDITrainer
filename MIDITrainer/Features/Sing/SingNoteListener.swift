import Foundation

/// Turns live pitch frames into one graded attempt: it feeds the recorder, keeps the
/// scrolling trace, and throttles the live wobble reading.
final class SingNoteListener {
    private static let liveMeterFrameInterval = 10

    let trace = SingPitchTrace()
    var onLiveWobble: ((Double?) -> Void)?

    private var recorder: SungNoteRecorder?
    private var finished: CheckedContinuation<SungNoteGrade?, Never>?
    private var framesSinceMeterUpdate = 0

    /// Resumes with the grade once the attempt ends, or nil if nothing gradable was sung or it was cancelled.
    func listen(target: Int) async -> SungNoteGrade? {
        framesSinceMeterUpdate = 0
        return await withCheckedContinuation { continuation in
            finished = continuation
            recorder = SungNoteRecorder(targetMidi: target)
        }
    }

    func receive(_ frames: [PitchFrame]) {
        guard recorder != nil else { return }
        trace.append(frames, at: Date())
        for frame in frames {
            recorder?.append(frame)
            if case .finished(let grade) = recorder?.status {
                return complete(with: grade)
            }
        }
        framesSinceMeterUpdate += frames.count
        if framesSinceMeterUpdate >= Self.liveMeterFrameInterval, let recorded = recorder?.frames {
            framesSinceMeterUpdate = 0
            onLiveWobble?(WobbleMeter.liveWidth(recorded))
        }
    }

    func cancel() {
        complete(with: nil)
    }

    private func complete(with grade: SungNoteGrade?) {
        recorder = nil
        finished?.resume(returning: grade)
        finished = nil
    }
}
