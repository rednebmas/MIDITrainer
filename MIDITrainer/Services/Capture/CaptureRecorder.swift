import Foundation

/// Splits everything played into sessions: the first MIDI event opens one, and a long silence or a full file ends it.
/// Not thread-safe; `MIDICapture` calls it from one queue.
nonisolated final class CaptureRecorder {
    struct Limits: Sendable {
        var silence: TimeInterval = 5 * 60
        var maxBytes = 4_000_000
    }

    /// What every session header carries besides its id: the device, the app version, the host clock's units,
    /// and whatever was true when the session began (app state, Bluetooth link).
    var context: [String: String]
    var onFinished: (URL) -> Void = { _ in }

    private let store: CaptureStore
    private let limits: Limits
    private var session: CaptureSessionFile?

    init(store: CaptureStore, limits: Limits = Limits(), context: [String: String] = [:]) {
        self.store = store
        self.limits = limits
        self.context = context
    }

    var isOpen: Bool { session != nil }

    func midi(_ record: CaptureRecord) {
        endIfSilent(at: record.wall)
        if let session, session.size >= limits.maxBytes { end(session, reason: "full", at: record.wall) }
        if let session {
            session.append(record)
        } else {
            open(with: record)
        }
    }

    /// Markers only matter beside the notes they explain, so one that arrives between sessions is dropped.
    func marker(_ name: String, info: [String: String]? = nil, at wall: Date = Date()) {
        session?.append(.marker(name, info: info, at: wall))
    }

    func endIfSilent(at now: Date) {
        guard let session, now.timeIntervalSince(session.lastMIDIAt) >= limits.silence else { return }
        end(session, reason: "silence", at: session.lastMIDIAt.addingTimeInterval(limits.silence))
    }

    func finish(reason: String, at now: Date) {
        if let session { end(session, reason: reason, at: now) }
    }

    private func open(with record: CaptureRecord) {
        session = try? CaptureSessionFile(in: store.recording, openedBy: record, context: context)
    }

    private func end(_ ended: CaptureSessionFile, reason: String, at end: Date) {
        ended.close(reason: reason, at: end)
        session = nil
        onFinished(store.finish(ended.url))
    }
}
