import Foundation

/// What the audio engine and the click did, each line with its time, kept in a file on this device. When a sound
/// that should be there is not, the file says why. It is never uploaded; `scripts/pull-audio-log.sh` reads it.
nonisolated final class AudioLog: @unchecked Sendable {
    static let shared = AudioLog(file: URL.applicationSupportDirectory.appending(path: "audio-log.txt"))

    private let file: URL
    private let limit: Int
    private let queue = DispatchQueue(label: "com.sambender.miditrainer.audio-log", qos: .utility)

    init(file: URL, limit: Int = 200_000) {
        self.file = file
        self.limit = limit
    }

    func note(_ event: String, at time: Date = Date()) {
        queue.async { self.append("\(CaptureCoding.stamp(time)) \(event)\n") }
    }

    /// Everything kept so far, the lines still on their way to the file included.
    func text() -> String {
        queue.sync { String(decoding: (try? Data(contentsOf: file)) ?? Data(), as: UTF8.self) }
    }

    private func append(_ line: String) {
        var log = (try? Data(contentsOf: file)) ?? Data()
        log.append(Data(line.utf8))
        if log.count > limit { log = Self.newerHalf(of: log) }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? log.write(to: file, options: .atomic)
    }

    /// A full log drops its older half, from the start of a line.
    private static func newerHalf(of log: Data) -> Data {
        let middle = log.startIndex + log.count / 2
        guard let lineEnd = log[middle...].firstIndex(of: 0x0A) else { return Data() }
        return Data(log[log.index(after: lineEnd)...])
    }
}
