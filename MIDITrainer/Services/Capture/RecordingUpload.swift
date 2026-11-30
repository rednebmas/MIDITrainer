import Foundation

/// A finished session as Memory Flash's `POST /midi-recordings` takes it. Everything is read from the file itself.
nonisolated struct RecordingUpload: Encodable, Equatable, Sendable {
    let sessionId: String
    let deviceName: String
    let startedAt: String
    let endedAt: String
    let eventCount: Int
    /// The session file, raw-DEFLATE compressed, as base64.
    let log: String

    /// `nil` when the file has no session header, which the server needs to file it.
    init?(sessionFile: Data) {
        let records = CaptureCoding.records(in: sessionFile)
        guard let header = records.first, header.marker == "sessionStarted",
              let session = header.info?["session"], let last = records.last(where: \.isMIDI),
              let packed = try? (sessionFile as NSData).compressed(using: .zlib) else { return nil }
        sessionId = session
        deviceName = header.info?["device"] ?? ""
        startedAt = header.wall.formatted(CaptureCoding.timestamp)
        endedAt = last.wall.formatted(CaptureCoding.timestamp)
        eventCount = records.count { $0.isMIDI }
        log = (packed as Data).base64EncodedString()
    }
}
