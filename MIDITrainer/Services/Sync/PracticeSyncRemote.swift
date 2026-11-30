import Foundation

nonisolated struct SyncEnrollment: Decodable, Equatable, Sendable {
    struct Device: Decodable, Equatable, Sendable {
        let number: Int
        let name: String
    }

    let generation: Int
    let device: Int
    let head: Int
    let devices: [Device]

    /// A device that rejoined under a new number is still listed under its old one, so
    /// entries are told apart by name.
    var otherDeviceNames: [String] {
        let ownName = devices.first { $0.number == device }?.name
        return Set(devices.map(\.name)).subtracting([ownName].compactMap { $0 }).sorted()
    }
}

nonisolated struct SyncPage: Decodable, Sendable {
    struct Entry: Decodable, Sendable {
        let seq: Int
        let device: Int
        let payload: String?
    }

    let head: Int
    let batches: [Entry]
}

nonisolated enum PracticeSyncError: Error, Equatable {
    case unauthorized
    case historyReset
    case appUpdateRequired
}

/// The account's ordered list of change batches. `generation` changes when the account's
/// history is replaced, which invalidates every device's place in the old list.
protocol PracticeSyncRemote {
    func enroll(deviceId: String, deviceName: String) async throws -> SyncEnrollment
    func batches(generation: Int, after seq: Int, device: Int) async throws -> SyncPage
    /// Returns the batch's place in the account's list.
    func upload(_ payload: String, generation: Int, device: Int) async throws -> Int
    func reset() async throws
}
