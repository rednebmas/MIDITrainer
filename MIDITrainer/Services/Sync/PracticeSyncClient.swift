import Foundation

struct PracticeSyncClient: PracticeSyncRemote {
    private nonisolated struct Upload: Encodable {
        let generation: Int
        let device: Int
        let payload: String
    }

    private nonisolated struct Acknowledgement: Decodable {}

    private nonisolated struct Receipt: Decodable {
        let seq: Int
    }

    private let api = CardsAPIClient()

    func enroll(deviceId: String, deviceName: String) async throws -> SyncEnrollment {
        try await translating {
            try await api.post(SyncEnrollment.self, "practice-sync/enroll", ["deviceId": deviceId, "deviceName": deviceName])
        }
    }

    func batches(generation: Int, after seq: Int, device: Int) async throws -> SyncPage {
        let query = ["generation": generation, "after": seq, "device": device].map { URLQueryItem(name: $0, value: String($1)) }
        return try await translating {
            try await api.get(SyncPage.self, "practice-sync/batches", query: query)
        }
    }

    func upload(_ payload: String, generation: Int, device: Int) async throws -> Int {
        let body = Upload(generation: generation, device: device, payload: payload)
        return try await translating {
            try await api.post(Receipt.self, "practice-sync/batches", body).seq
        }
    }

    func reset() async throws {
        _ = try await translating {
            try await api.post(Acknowledgement.self, "practice-sync/reset", [String: String]())
        }
    }

    private func translating<Response>(_ request: () async throws -> Response) async throws -> Response {
        do {
            return try await request()
        } catch CardsAPIClient.Failure.unauthorized {
            throw PracticeSyncError.unauthorized
        } catch CardsAPIClient.Failure.rejected(status: 409, _) {
            throw PracticeSyncError.historyReset
        }
    }
}
