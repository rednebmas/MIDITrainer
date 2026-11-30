import Combine
import Foundation

/// Carries the melody settings (key, scale, source, length, tempo, octaves, degrees) between
/// devices: local changes are recorded for upload, and the newest recorded settings are adopted
/// after a sync.
final class SyncedSettingsLink {
    private let settingsStore: SettingsStore
    private let repository: SyncRepository
    private var cancellables: Set<AnyCancellable> = []

    init(settingsStore: SettingsStore, repository: SyncRepository) {
        self.settingsStore = settingsStore
        self.repository = repository
        settingsStore.$settings
            .dropFirst()
            .sink { [weak self] in self?.record($0) }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: .practiceHistoryDidChange)
            .sink { [weak self] _ in self?.adoptLatest() }
            .store(in: &cancellables)
    }

    func recordCurrent() {
        record(settingsStore.settings)
    }

    private var latest: PracticeSettingsSnapshot? {
        guard let json = try? repository.latestSettingsJSON() else { return nil }
        return try? JSONDecoder().decode(PracticeSettingsSnapshot.self, from: Data(json.utf8))
    }

    private func record(_ settings: PracticeSettingsSnapshot) {
        guard settings != latest, let data = try? JSONEncoder().encode(settings) else { return }
        try? repository.recordSettings(json: String(decoding: data, as: UTF8.self))
    }

    private func adoptLatest() {
        guard let latest, latest != settingsStore.settings else { return }
        settingsStore.update(latest)
    }
}
