import Foundation

/// One capture session being written. Every record goes straight to the file, so a killed app loses nothing it had received.
nonisolated final class CaptureSessionFile {
    static let format = "1"

    let id = UUID()
    let url: URL
    private(set) var lastMIDIAt: Date
    private(set) var size = 0
    private let handle: FileHandle

    /// The session's clock starts at the event that opened it.
    init(in folder: URL, openedBy first: CaptureRecord, context: [String: String]) throws {
        let stamp = first.wall.formatted(CaptureCoding.timestamp).filter { $0.isLetter || $0.isNumber }
        url = folder.appending(path: "\(stamp)-\(id.uuidString).jsonl")
        lastMIDIAt = first.wall
        let unlockedOnce: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: unlockedOnce) else {
            throw CocoaError(.fileWriteUnknown)
        }
        handle = try FileHandle(forWritingTo: url)
        let header = context.merging(["format": Self.format, "session": id.uuidString]) { _, fixed in fixed }
        append(.marker("sessionStarted", info: header, host: first.host, at: first.wall))
        append(first)
    }

    func append(_ record: CaptureRecord) {
        guard let line = try? CaptureCoding.line(for: record) else { return }
        try? handle.write(contentsOf: line)
        size += line.count
        if record.isMIDI { lastMIDIAt = record.wall }
    }

    func close(reason: String, at end: Date) {
        append(.marker("sessionEnded", info: ["reason": reason], at: end))
        try? handle.synchronize()
        try? handle.close()
    }
}
