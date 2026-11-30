import Foundation

protocol RecordingRemote: Sendable {
    /// Returns the session id the server stored. Uploading a session it already has succeeds again.
    func upload(_ recording: RecordingUpload) async throws -> String
}

nonisolated struct MemoryFlashRecordingRemote: RecordingRemote {
    private struct Receipt: Decodable {
        let sessionId: String
    }

    func upload(_ recording: RecordingUpload) async throws -> String {
        try await CardsAPIClient().post(Receipt.self, "midi-recordings", recording).sessionId
    }
}

/// Sends finished sessions to Memory Flash, oldest first. A file leaves the device only after the server names it back.
final class CaptureUploader {
    enum Outcome: Equatable {
        case allUploaded
        case waiting
    }

    /// What may pile up on a device that can't upload (signed out, or offline for a long time).
    static let localLimit = 200_000_000

    private let store: CaptureStore
    private let remote: RecordingRemote
    private var isUploading = false

    init(store: CaptureStore, remote: RecordingRemote = MemoryFlashRecordingRemote()) {
        self.store = store
        self.remote = remote
    }

    @discardableResult
    func uploadPending() async -> Outcome {
        guard !isUploading else { return .waiting }
        isUploading = true
        defer { isUploading = false }
        for file in store.pendingFiles() {
            guard await send(file) else { break }
        }
        store.prune(keeping: Self.localLimit)
        return store.pendingFiles().isEmpty ? .allUploaded : .waiting
    }

    /// `false` stops this pass: the server is unreachable or wants a login, so later files would fail the same way.
    private func send(_ file: URL) async -> Bool {
        guard let recording = await Self.recording(in: file) else { return true }
        do {
            if try await remote.upload(recording) == recording.sessionId { store.remove(file) }
            return true
        } catch CardsAPIClient.Failure.rejected {
            return true
        } catch {
            return false
        }
    }

    @concurrent
    private nonisolated static func recording(in file: URL) async -> RecordingUpload? {
        (try? Data(contentsOf: file)).flatMap(RecordingUpload.init(sessionFile:))
    }
}
