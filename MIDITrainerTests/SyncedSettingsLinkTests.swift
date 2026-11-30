import XCTest
@testable import MIDITrainer

final class SyncedSettingsLinkTests: XCTestCase {
    private func makeStore() -> SettingsStore {
        SettingsStore(defaults: UserDefaults(suiteName: "sync_\(UUID().uuidString)")!)
    }

    private func settings(bpm: Int) -> PracticeSettingsSnapshot {
        PracticeSettingsSnapshot(bpm: bpm)
    }

    func testChangeOnOneDeviceIsAdoptedOnTheOtherAfterASync() throws {
        let (first, second) = try SyncTestDevice.pair()
        let firstStore = makeStore()
        let secondStore = makeStore()
        let links = [
            SyncedSettingsLink(settingsStore: firstStore, repository: first.sync),
            SyncedSettingsLink(settingsStore: secondStore, repository: second.sync)
        ]

        firstStore.settings = settings(bpm: 132)
        try first.send(to: second)
        NotificationCenter.default.post(name: .practiceHistoryDidChange, object: false)

        XCTAssertEqual(secondStore.settings.bpm, 132)
        XCTAssertEqual(secondStore.adoptedSettings, secondStore.settings)
        XCTAssertFalse(try second.sync.hasPendingChanges())
        XCTAssertEqual(links.count, 2)
    }

    func testJoiningSendsTheCurrentSettingsOnce() throws {
        let device = SyncTestDevice()
        let store = makeStore()
        store.settings = settings(bpm: 96)
        let link = SyncedSettingsLink(settingsStore: store, repository: device.sync)
        try device.sync.enroll(generation: 1, device: 1, replacingLocalHistory: false)

        link.recordCurrent()
        link.recordCurrent()

        XCTAssertEqual(try device.count("synced_settings"), 1)
    }

    func testChangingSettingsByHandEndsTheAdoptedState() {
        let store = makeStore()
        store.adopt(settings(bpm: 100))
        store.settings = settings(bpm: 101)
        XCTAssertNil(store.adoptedSettings)
    }
}
