import Foundation

/// The thread-safe front of the recorder: MIDI arrives on CoreMIDI's thread and on the main thread,
/// and everything is written in order on one queue. A timer ends a session that has gone silent.
nonisolated final class CaptureJournal: @unchecked Sendable {
    private static let silenceCheck: DispatchTimeInterval = .seconds(30)

    private let queue = DispatchQueue(label: "com.sambender.miditrainer.capture")
    private let recorder: CaptureRecorder
    private let timer: DispatchSourceTimer
    private var isFinished = false

    /// `onFinished` is called on the journal's queue with each session file that is ready to upload.
    init(store: CaptureStore, context: [String: String], onFinished: @escaping @Sendable (URL) -> Void) {
        recorder = CaptureRecorder(store: store, context: context)
        recorder.onFinished = onFinished
        timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.silenceCheck, repeating: Self.silenceCheck)
        timer.setEventHandler { [weak self] in self?.recorder.endIfSilent(at: Date()) }
        timer.resume()
    }

    deinit {
        timer.cancel()
    }

    func midi(_ record: CaptureRecord) {
        queue.async {
            guard !self.isFinished else { return }
            self.recorder.midi(record)
        }
    }

    /// Ends the open session now and takes nothing more; a packet still on its way in is dropped.
    func finish(reason: String) {
        queue.sync {
            isFinished = true
            recorder.finish(reason: reason, at: Date())
        }
    }

    func marker(_ name: String, info: [String: String]? = nil) {
        let now = Date()
        queue.async { self.recorder.marker(name, info: info, at: now) }
    }

    /// Changes what the next session's header says about the moment it began.
    func note(_ key: String, is value: String) {
        queue.async { self.recorder.context[key] = value }
    }
}
