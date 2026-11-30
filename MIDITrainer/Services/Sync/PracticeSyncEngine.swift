import Foundation

extension Notification.Name {
    /// Posted after a sync has written another device's changes. `object` is `true` when
    /// this device's whole history was replaced.
    static let practiceHistoryDidChange = Notification.Name("practiceHistoryDidChange")
}

/// Keeps this device's practice history the same as the account's: reads the other devices'
/// change batches in order, then uploads its own.
nonisolated final class PracticeSyncEngine {
    enum Readiness: Equatable {
        case ready(replacedHistory: Bool)
        case needsChoice(SyncEnrollment)
    }

    enum HistoryChoice {
        case account
        case thisDevice
    }

    private let repository: SyncRepository
    private let remote: PracticeSyncRemote
    private let deviceName: String
    private let backupURL: URL

    init(repository: SyncRepository, remote: PracticeSyncRemote, deviceName: String, backupURL: URL) {
        self.repository = repository
        self.remote = remote
        self.deviceName = deviceName
        self.backupURL = backupURL
    }

    /// Turns syncing on. The first device seeds the account with its history, and a device
    /// with no answers of its own takes the account's. A device with both must choose.
    @concurrent
    func enable() async throws -> Readiness {
        let state = try repository.state()
        let enrollment = try await remote.enroll(deviceId: state.deviceId, deviceName: deviceName)
        if state.generation == enrollment.generation {
            try repository.setEnabled(true)
            return .ready(replacedHistory: false)
        }
        if enrollment.head == 0 {
            try join(enrollment, replacingLocalHistory: false)
            return .ready(replacedHistory: false)
        }
        guard try !repository.hasHistory() else { return .needsChoice(enrollment) }
        try await takeAccountHistory()
        return .ready(replacedHistory: true)
    }

    @concurrent
    func resolve(_ choice: HistoryChoice, for enrollment: SyncEnrollment) async throws {
        switch choice {
        case .account:
            try repository.backUp(to: backupURL)
            try await takeAccountHistory()
        case .thisDevice:
            try await remote.reset()
            try join(try await enroll(), replacingLocalHistory: false)
        }
    }

    @concurrent
    func sync() async throws {
        do {
            try await syncOnce()
        } catch SyncInterruption.unknownOwnBatch {
            try repository.forgetDeviceIdentity()
            try await syncOnce()
        }
    }

    private func syncOnce() async throws {
        var state = try repository.state()
        guard state.isEnabled, let generation = state.generation else { return }
        do {
            if state.device == 0 { state = try await takeNewNumber(generation: generation) }
            try await pull(state, generation: generation)
            try await push(state, generation: generation)
            try repository.markSynced()
        } catch PracticeSyncError.historyReset {
            try repository.unenroll()
            throw PracticeSyncError.historyReset
        }
    }

    private func enroll() async throws -> SyncEnrollment {
        try await remote.enroll(deviceId: try repository.state().deviceId, deviceName: deviceName)
    }

    /// The emptied database joins under a new number, so it is sent every batch again,
    /// including the ones this device uploaded before.
    private func takeAccountHistory() async throws {
        try repository.forgetDeviceIdentity()
        try join(try await enroll(), replacingLocalHistory: true)
    }

    private func takeNewNumber(generation: Int) async throws -> SyncState {
        let enrollment = try await enroll()
        guard enrollment.generation == generation else { throw PracticeSyncError.historyReset }
        try repository.assignDevice(enrollment.device)
        return try repository.state()
    }

    private func join(_ enrollment: SyncEnrollment, replacingLocalHistory: Bool) throws {
        try repository.enroll(
            generation: enrollment.generation,
            device: enrollment.device,
            replacingLocalHistory: replacingLocalHistory
        )
    }

    private func pull(_ state: SyncState, generation: Int) async throws {
        var cursor = state.cursor
        while true {
            let page = try await remote.batches(generation: generation, after: cursor, device: state.device)
            for entry in page.batches {
                try apply(entry, state: state)
                cursor = entry.seq
            }
            if cursor >= page.head || page.batches.isEmpty { return }
        }
    }

    /// A batch from this device's number that this database never recorded uploading means
    /// the database was rolled back or copied, and can no longer speak for that number.
    private func apply(_ entry: SyncPage.Entry, state: SyncState) throws {
        guard let payload = entry.payload else {
            guard entry.device != state.device || entry.seq <= state.pushedSeq else { throw SyncInterruption.unknownOwnBatch }
            return try repository.advanceCursor(to: entry.seq)
        }
        let batch = try SyncBatch(encoded: payload)
        guard batch.schema <= state.schema else { throw PracticeSyncError.appUpdateRequired }
        try repository.apply(batch, seq: entry.seq)
    }

    private func push(_ state: SyncState, generation: Int) async throws {
        while let outgoing = try repository.nextOutgoingBatch() {
            let seq = try await remote.upload(try outgoing.batch.encoded(), generation: generation, device: state.device)
            try repository.markPushed(outgoing, seq: seq)
        }
    }
}

private nonisolated enum SyncInterruption: Error {
    case unknownOwnBatch
}
