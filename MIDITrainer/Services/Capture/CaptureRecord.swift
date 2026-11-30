import Foundation

/// One line of a capture session file. A line with `bytes` is a MIDI packet; a line with `marker` is a lifecycle event.
/// The format is documented in docs/midi-capture.md.
nonisolated struct CaptureRecord: Codable, Equatable, Sendable {
    enum Transport: String, Codable, Sendable {
        case coreMIDI = "coremidi"
        case bluetooth = "ble"
    }

    let wall: Date
    let host: UInt64
    var source: String? = nil
    var transport: Transport? = nil
    var bytes: String? = nil
    var marker: String? = nil
    var info: [String: String]? = nil

    static func midi(source: String, transport: Transport, host: UInt64, bytes: [UInt8], at wall: Date = Date()) -> CaptureRecord {
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        return CaptureRecord(wall: wall, host: host, source: source, transport: transport, bytes: hex)
    }

    static func marker(_ name: String, info: [String: String]? = nil, host: UInt64 = mach_absolute_time(), at wall: Date = Date()) -> CaptureRecord {
        CaptureRecord(wall: wall, host: host, marker: name, info: info)
    }

    var isMIDI: Bool { bytes != nil }
}

nonisolated enum CaptureCoding {
    private static let timestamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// The format cuts off below the millisecond; half a millisecond more makes that rounding, so a time read
    /// back from a file is written out as the same text.
    static func stamp(_ date: Date) -> String {
        date.addingTimeInterval(0.0005).formatted(timestamp)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(stamp(date))
        }
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            try timestamp.parse(try decoder.singleValueContainer().decode(String.self))
        }
        return decoder
    }()

    static func line(for record: CaptureRecord) throws -> Data {
        try encoder.encode(record) + Data([0x0A])
    }

    /// Lines that don't parse are skipped: a file can end mid-line if the app was killed while writing.
    static func records(in file: Data) -> [CaptureRecord] {
        file.split(separator: 0x0A).compactMap { try? decoder.decode(CaptureRecord.self, from: $0) }
    }
}
