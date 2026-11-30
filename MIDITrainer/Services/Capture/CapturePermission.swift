import Foundation

protocol CapturePermissionRemote: Sendable {
    /// Whether the signed-in Memory Flash account may record. Throws `CardsAPIClient.Failure.unauthorized` when signed out.
    func mayRecord() async throws -> Bool
}

nonisolated struct MemoryFlashPermissionRemote: CapturePermissionRemote {
    private struct Answer: Decodable {
        let mayRecord: Bool
    }

    /// With no login on the device there is nobody to ask about, and nothing is sent.
    func mayRecord() async throws -> Bool {
        let client = CardsAPIClient()
        guard await client.hasStoredLogin() else { throw CardsAPIClient.Failure.unauthorized }
        return try await client.get(Answer.self, "midi-recordings/permission").mayRecord
    }
}

/// Whether this device records what is played. Memory Flash decides, per account; until it has said yes the app
/// records nothing. The last answer is remembered, so an allowed account records from the moment the app starts.
final class CapturePermission {
    enum Verdict: Equatable {
        case allowed
        /// Signed in to an account that may not record.
        case refused
        case signedOut
    }

    private static let key = "com.sambender.miditrainer.captureAllowed"

    var onVerdict: (Verdict) -> Void = { _ in }
    private(set) var isAllowed: Bool {
        didSet { defaults.set(isAllowed, forKey: Self.key) }
    }

    private let remote: CapturePermissionRemote
    private let defaults: UserDefaults

    init(remote: CapturePermissionRemote = MemoryFlashPermissionRemote(), defaults: UserDefaults = .standard) {
        self.remote = remote
        self.defaults = defaults
        isAllowed = defaults.bool(forKey: Self.key)
    }

    /// Asks the server. With no answer (offline, or a server that doesn't know the question) the last one stands.
    func refresh() async {
        do {
            settle(try await remote.mayRecord() ? .allowed : .refused)
        } catch CardsAPIClient.Failure.unauthorized {
            settle(.signedOut)
        } catch {}
    }

    private func settle(_ verdict: Verdict) {
        isAllowed = verdict == .allowed
        onVerdict(verdict)
    }
}
