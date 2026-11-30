import XCTest
@testable import MIDITrainer

/// The account's batch list, held in memory. Pages are two batches long.
final class FakeSyncRemote: PracticeSyncRemote {
    private(set) var generation = 1
    private(set) var batches: [(device: Int, payload: String)] = []
    private var devices: [String: SyncEnrollment.Device] = [:]

    func enroll(deviceId: String, deviceName: String) async throws -> SyncEnrollment {
        let number = devices[deviceId]?.number ?? devices.count + 1
        devices[deviceId] = SyncEnrollment.Device(number: number, name: deviceName)
        return SyncEnrollment(generation: generation, device: number, head: batches.count, devices: Array(devices.values))
    }

    func batches(generation: Int, after seq: Int, device: Int) async throws -> SyncPage {
        guard generation == self.generation else { throw PracticeSyncError.historyReset }
        let entries = batches.enumerated().dropFirst(seq).prefix(2).map { index, batch in
            SyncPage.Entry(seq: index + 1, device: batch.device, payload: batch.device == device ? nil : batch.payload)
        }
        return SyncPage(head: batches.count, batches: Array(entries))
    }

    func upload(_ payload: String, generation: Int, device: Int) async throws -> Int {
        guard generation == self.generation else { throw PracticeSyncError.historyReset }
        batches.append((device, payload))
        return batches.count
    }

    func reset() async throws {
        generation += 1
        batches = []
    }
}

final class PracticeSyncEngineTests: XCTestCase {
    private let remote = FakeSyncRemote()
    private let backupURL = URL(fileURLWithPath: NSTemporaryDirectory() + "backup_\(UUID().uuidString).sqlite")

    private func engine(for device: SyncTestDevice, named name: String) -> PracticeSyncEngine {
        PracticeSyncEngine(repository: device.sync, remote: remote, deviceName: name, backupURL: backupURL)
    }

    private func assertThrows(_ expected: PracticeSyncError, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("Expected \(expected)")
        } catch {
            XCTAssertEqual(error as? PracticeSyncError, expected)
        }
    }

    func testFirstDeviceSeedsTheAccountAndAnEmptyDeviceTakesIt() async throws {
        let iPad = SyncTestDevice()
        let phone = SyncTestDevice()
        for _ in 0..<3 { try iPad.answerQuestion() }

        let seeded = try await engine(for: iPad, named: "iPad").enable()
        try await engine(for: iPad, named: "iPad").sync()
        let joined = try await engine(for: phone, named: "iPhone").enable()
        try await engine(for: phone, named: "iPhone").sync()

        XCTAssertEqual(seeded, .ready(replacedHistory: false))
        XCTAssertEqual(joined, .ready(replacedHistory: true))
        XCTAssertEqual(try phone.linkedAttemptCount(), 3)
        XCTAssertNotNil(try phone.sync.state().lastSyncedAt)
    }

    func testChangesFlowBothWaysWithoutEchoing() async throws {
        let iPad = SyncTestDevice()
        let phone = SyncTestDevice()
        let iPadEngine = engine(for: iPad, named: "iPad")
        let phoneEngine = engine(for: phone, named: "iPhone")
        _ = try await iPadEngine.enable()
        _ = try await phoneEngine.enable()

        try iPad.answerQuestion()
        try phone.answerQuestion()
        try await iPadEngine.sync()
        try await phoneEngine.sync()
        try await iPadEngine.sync()
        let uploads = remote.batches.count
        try await phoneEngine.sync()
        try await iPadEngine.sync()

        XCTAssertEqual(try iPad.linkedAttemptCount(), 2)
        XCTAssertEqual(try phone.linkedAttemptCount(), 2)
        XCTAssertEqual(remote.batches.count, uploads)
    }

    func testDeviceWithItsOwnHistoryMustChooseAndCanTakeTheAccounts() async throws {
        let iPad = SyncTestDevice()
        let phone = SyncTestDevice()
        try iPad.answerQuestion()
        try iPad.answerQuestion()
        try phone.answerQuestion()
        _ = try await engine(for: iPad, named: "iPad").enable()
        try await engine(for: iPad, named: "iPad").sync()

        let phoneEngine = engine(for: phone, named: "iPhone")
        guard case .needsChoice(let enrollment) = try await phoneEngine.enable() else { return XCTFail("Expected a choice") }
        XCTAssertEqual(enrollment.otherDeviceNames, ["iPad"])
        XCTAssertEqual(try phone.count("note_attempt"), 1)

        try await phoneEngine.resolve(.account, for: enrollment)
        try await phoneEngine.sync()

        XCTAssertEqual(try phone.linkedAttemptCount(), 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.path))
    }

    func testChoosingThisDeviceReplacesTheAccountAndDetachesTheOther() async throws {
        let iPad = SyncTestDevice()
        let phone = SyncTestDevice()
        try iPad.answerQuestion()
        try phone.answerQuestion()
        try phone.answerQuestion()
        let iPadEngine = engine(for: iPad, named: "iPad")
        let phoneEngine = engine(for: phone, named: "iPhone")
        _ = try await iPadEngine.enable()
        try await iPadEngine.sync()
        guard case .needsChoice(let enrollment) = try await phoneEngine.enable() else { return XCTFail("Expected a choice") }

        try await phoneEngine.resolve(.thisDevice, for: enrollment)
        try await phoneEngine.sync()
        await assertThrows(.historyReset) { try await iPadEngine.sync() }

        XCTAssertEqual(try iPad.count("note_attempt"), 1)
        XCTAssertNil(try iPad.sync.state().generation)
        guard case .needsChoice(let again) = try await iPadEngine.enable() else { return XCTFail("Expected a choice") }
        try await iPadEngine.resolve(.account, for: again)
        try await iPadEngine.sync()
        XCTAssertEqual(try iPad.linkedAttemptCount(), 2)
    }

    func testDeviceThatTakesTheAccountsHistoryAlsoGetsBackWhatItUploadedBefore() async throws {
        let iPad = SyncTestDevice()
        let phone = SyncTestDevice()
        let iPadEngine = engine(for: iPad, named: "iPad")
        let phoneEngine = engine(for: phone, named: "iPhone")
        try iPad.answerQuestion()
        _ = try await iPadEngine.enable()
        try await iPadEngine.sync()
        _ = try await phoneEngine.enable()
        try phone.answerQuestion()
        try await phoneEngine.sync()

        try phone.sync.unenroll()
        guard case .needsChoice(let enrollment) = try await phoneEngine.enable() else { return XCTFail("Expected a choice") }
        try await phoneEngine.resolve(.account, for: enrollment)
        try await phoneEngine.sync()

        XCTAssertEqual(try phone.linkedAttemptCount(), 2)
    }

    func testDatabaseRestoredOnAnotherInstallTakesANewNumberAndCatchesUp() async throws {
        let (iPad, phone, iPadEngine, phoneEngine) = try await syncedPair()
        try phone.sync.noteInstallation("old phone")
        _ = try iPad.mistakes.insert(seed: 7, settings: PracticeSettingsSnapshot())
        try phone.mistakes.incrementAllCounters()
        try await iPadEngine.sync()
        try await phoneEngine.sync()

        try phone.sync.noteInstallation("new phone")
        try phone.answerQuestion()
        try iPad.mistakes.incrementAllCounters()
        try await iPadEngine.sync()
        try await phoneEngine.sync()
        try await iPadEngine.sync()

        let number = try phone.sync.state().device
        XCTAssertGreaterThan(number, 2)
        XCTAssertEqual(try phone.query("SELECT gid / \(SyncSchema.deviceMultiplier) FROM note_attempt;"), [[.integer(Int64(number))]])
        XCTAssertEqual(try iPad.linkedAttemptCount(), 1)
        XCTAssertEqual(try iPad.mistakes.loadAll().map(\.questionsWaited), [2])
        XCTAssertEqual(try phone.mistakes.loadAll().map(\.questionsWaited), [2])
    }

    func testRolledBackDatabaseNoticesItsOwnUnknownUploadsAndStartsOver() async throws {
        let (iPad, phone, iPadEngine, phoneEngine) = try await syncedPair()
        try phone.answerQuestion()
        try await phoneEngine.sync()
        try phone.execute("DELETE FROM note_attempt; UPDATE sync_meta SET cursor = 0, pushedSeq = 0; DELETE FROM sync_outbox;")

        try await phoneEngine.sync()
        try await iPadEngine.sync()

        XCTAssertGreaterThan(try phone.sync.state().device, 2)
        XCTAssertEqual(try phone.linkedAttemptCount(), 1)
        XCTAssertEqual(try iPad.linkedAttemptCount(), 1)
    }

    private func syncedPair() async throws -> (SyncTestDevice, SyncTestDevice, PracticeSyncEngine, PracticeSyncEngine) {
        let iPad = SyncTestDevice()
        let phone = SyncTestDevice()
        let engines = (engine(for: iPad, named: "iPad"), engine(for: phone, named: "iPhone"))
        _ = try await engines.0.enable()
        _ = try await engines.1.enable()
        return (iPad, phone, engines.0, engines.1)
    }

    func testPausedDeviceSendsNothingAndResumesWithoutAChoice() async throws {
        let iPad = SyncTestDevice()
        let iPadEngine = engine(for: iPad, named: "iPad")
        _ = try await iPadEngine.enable()
        try iPad.sync.setEnabled(false)
        try iPad.answerQuestion()

        try await iPadEngine.sync()
        XCTAssertTrue(remote.batches.isEmpty)

        let resumed = try await iPadEngine.enable()
        try await iPadEngine.sync()
        XCTAssertEqual(resumed, .ready(replacedHistory: false))
        XCTAssertEqual(remote.batches.count, 1)
    }

    func testBatchFromANewerAppVersionStopsTheSync() async throws {
        let phone = SyncTestDevice()
        let phoneEngine = engine(for: phone, named: "iPhone")
        _ = try await phoneEngine.enable()
        let newer = SyncBatch(schema: try phone.sync.state().schema + 1, device: 9, ticks: 0, tables: [])
        _ = try await remote.upload(try newer.encoded(), generation: 1, device: 9)

        await assertThrows(.appUpdateRequired) { try await phoneEngine.sync() }
        XCTAssertEqual(try phone.sync.state().cursor, 0)
    }
}
