import Foundation

nonisolated struct SyncTableChanges: Codable, Equatable, Sendable {
    var name: String
    var columns: [String]
    var rows: [[RowValue]]
    var deleted: [Int64]
}

/// One device's changes since its last upload. `ticks` is that device's running count of
/// answered questions, its share of the clock that queued mistakes wait against.
nonisolated struct SyncBatch: Codable, Equatable, Sendable {
    var schema: Int
    var device: Int
    var ticks: Int
    var tables: [SyncTableChanges]

    func encoded() throws -> String {
        let json = try JSONEncoder().encode(self)
        return try (json as NSData).compressed(using: .zlib).base64EncodedString()
    }

    init(schema: Int, device: Int, ticks: Int, tables: [SyncTableChanges]) {
        self.schema = schema
        self.device = device
        self.ticks = ticks
        self.tables = tables
    }

    init(encoded: String) throws {
        guard let compressed = Data(base64Encoded: encoded) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Sync batch is not base64"))
        }
        let json = try (compressed as NSData).decompressed(using: .zlib) as Data
        self = try JSONDecoder().decode(SyncBatch.self, from: json)
    }
}
