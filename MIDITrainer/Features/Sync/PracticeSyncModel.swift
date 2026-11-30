import Combine
import UIKit

/// Turns syncing on and off, runs it while the app is open, and reports how it's going.
final class PracticeSyncModel: ObservableObject {
    enum Problem: Equatable {
        case needsLogin
        case historyReset
        case appUpdateRequired
        case failed
    }

    @Published private(set) var isEnabled = false
    @Published private(set) var isBusy = false
    @Published private(set) var lastSyncedAt: Date?
    @Published private(set) var problem: Problem?
    @Published private(set) var pendingChoice: SyncEnrollment?

    private static let pollSeconds = 30

    private let repository: SyncRepository
    private let engine: PracticeSyncEngine
    private let settingsLink: SyncedSettingsLink
    private var polling: Task<Void, Never>?

    init(settingsStore: SettingsStore, repository: SyncRepository = .live(), remote: PracticeSyncRemote = PracticeSyncClient()) {
        self.repository = repository
        settingsLink = SyncedSettingsLink(settingsStore: settingsStore, repository: repository)
        if let installation = UIDevice.current.identifierForVendor { try? repository.noteInstallation(installation.uuidString) }
        engine = PracticeSyncEngine(
            repository: repository,
            remote: remote,
            deviceName: UIDevice.current.name,
            backupURL: Database.backupBeforeSyncURL
        )
        readState()
    }

    func setEnabled(_ isOn: Bool) {
        guard isOn else { return pause() }
        run {
            switch try await self.engine.enable() {
            case .ready(let replacedHistory): try await self.finishJoining(replacedHistory: replacedHistory)
            case .needsChoice(let enrollment): self.pendingChoice = enrollment
            }
        }
    }

    func choose(_ choice: PracticeSyncEngine.HistoryChoice) {
        guard let enrollment = pendingChoice else { return }
        pendingChoice = nil
        run {
            try await self.engine.resolve(choice, for: enrollment)
            try await self.finishJoining(replacedHistory: choice == .account)
        }
    }

    func cancelChoice() {
        pendingChoice = nil
    }

    func syncNow() {
        run { try await self.sync() }
    }

    func appBecameActive() {
        polling?.cancel()
        polling = Task { [weak self] in
            while !Task.isCancelled {
                self?.syncQuietly()
                try? await Task.sleep(for: .seconds(Self.pollSeconds))
            }
        }
    }

    func appEnteredBackground() {
        polling?.cancel()
        syncQuietly()
    }

    private func syncQuietly() {
        guard isEnabled, problem == nil || problem == .failed else { return }
        syncNow()
    }

    private func pause() {
        try? repository.setEnabled(false)
        problem = nil
        readState()
    }

    private func finishJoining(replacedHistory: Bool) async throws {
        readState()
        if replacedHistory {
            announceChange(replacedHistory: true)
        } else {
            settingsLink.recordCurrent()
        }
        try await sync()
    }

    private func sync() async throws {
        let cursor = try? repository.state().cursor
        defer {
            if (try? repository.state().cursor) != cursor { announceChange(replacedHistory: false) }
        }
        try await engine.sync()
    }

    /// One piece of sync work at a time, kept alive if the app is backgrounded part-way.
    private func run(_ work: @escaping () async throws -> Void) {
        guard !isBusy else { return }
        isBusy = true
        let assertion = UIApplication.shared.beginBackgroundTask()
        Task {
            do {
                try await work()
                problem = nil
            } catch {
                problem = Self.problem(for: error)
            }
            readState()
            isBusy = false
            UIApplication.shared.endBackgroundTask(assertion)
        }
    }

    private func readState() {
        guard let state = try? repository.state() else { return }
        isEnabled = state.isEnabled
        lastSyncedAt = state.lastSyncedAt
    }

    private func announceChange(replacedHistory: Bool) {
        NotificationCenter.default.post(name: .practiceHistoryDidChange, object: replacedHistory)
    }

    private static func problem(for error: Error) -> Problem {
        switch error as? PracticeSyncError {
        case .unauthorized: .needsLogin
        case .historyReset: .historyReset
        case .appUpdateRequired: .appUpdateRequired
        case nil: .failed
        }
    }
}
