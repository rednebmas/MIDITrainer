import Foundation

/// The thread-safe front of the recorder: MIDI arrives on CoreMIDI's thread and on the main thread,
/// and everything is written in order on one queue. A timer ends a session that has gone silent.
nonisolated final class CaptureJournal: @unchecked Sendable {
    private static let silenceCheck: DispatchTimeInterval = .seconds(30)

    private let queue = DispatchQueue(label: "com.sambender.miditrainer.capture")
    private let recorder: CaptureRecorder
    private let timer: DispatchSourceTimer

    /// `onFinished` is called on the journal's queue with each session file that is ready to upload.
    init(store: CaptureStore, context: [String: String], onFinished: @escaping @Sendable (URL) -> Void) {
        recorder = CaptureRecorder(store: store, context: context)
        recorder.onFinished = onFinished
        timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.silenceCheck, repeating: Self.silenceCheck)
        timer.setEventHandler { [weak self] in self?.recorder.endIfSilent(at: Date()) }
        timer.resume()
    }

    func midi(_ record: CaptureRecord) {
        queue.async { self.recorder.midi(record) }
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
