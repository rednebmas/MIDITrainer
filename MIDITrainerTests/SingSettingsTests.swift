import XCTest
@testable import MIDITrainer

@MainActor
final class SingSettingsTests: XCTestCase {
    private let low = "com.sambender.miditrainer.singingRangeLow"
    private let high = "com.sambender.miditrainer.singingRangeHigh"
    private let defaults = UserDefaults(suiteName: "SingSettingsTests-\(UUID().uuidString)")!
    private var stores: [SettingsStore] = []

    /// Stores stay alive for the whole test: releasing one inside an XCTAssert
    /// autoclosure trips a main-actor deinit crash in the Swift runtime.
    private func openStore() -> SettingsStore {
        let store = SettingsStore(defaults: defaults)
        stores.append(store)
        return store
    }

    func testDefaultsAreAToMiddleCAndOneSecondHold() {
        let store = openStore()
        XCTAssertEqual(store.singingRange, 45...60)
        XCTAssertEqual(store.singingHoldSeconds, 1.0)
    }

    func testStoredOldDefaultMovesToMiddleCOnce() {
        defaults.set(45, forKey: low)
        defaults.set(57, forKey: high)
        let migrated = openStore()
        XCTAssertEqual(migrated.singingRange, 45...60)

        migrated.singingRangeHigh = 57
        let reopened = openStore()
        XCTAssertEqual(reopened.singingRange, 45...57, "a range chosen after the migration stays")
    }

    func testOtherStoredRangesAreLeftAlone() {
        defaults.set(43, forKey: low)
        defaults.set(57, forKey: high)
        let store = openStore()
        XCTAssertEqual(store.singingRange, 43...57)
    }
}
