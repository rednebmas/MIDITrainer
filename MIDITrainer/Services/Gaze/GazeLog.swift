#if DEBUG
import Foundation

/// Where his eyes were on the lesson page, a line of JSON every tenth of a second, beside the bar the music was
/// on. Kept on the device in `Application Support/gaze-log.jsonl` and never uploaded;
/// `scripts/gaze/pull.sh` copies it off and sums it up.
final class GazeLog {
    struct Line: Encodable {
        var t = Date().timeIntervalSince1970
        var event: String?
        var lesson: String?
        var page: Int?
        var face: Bool?
        var orientation: String?
        /// Where on the screen, in points, as drawn.
        var screen: [Int]?
        /// The camera's calibrated guess before smoothing, for tuning the smoothing.
        var raw: [Int]?
        /// Where on the page, as fractions of its width and height; left out when off the page.
        var onPage: [Double]?
        /// The bar under his eyes, when they are on one.
        var lookingSection: String?
        var lookingBar: Int?
        /// The bar of the section playing (else the one he last touched) nearest his eyes, on or off a bar.
        var nearestBar: Int?
        var playing: String?
        var musicBar: Int?
        var repeating: String?
        var errorPoints: Double?
    }

    static let shared = GazeLog()

    private let queue = DispatchQueue(label: "gaze-log")
    private let url = URL.applicationSupportDirectory.appending(path: "gaze-log.jsonl")
    private let encoder = JSONEncoder()

    func event(_ name: String, errorPoints: Double? = nil, orientation: String? = nil) {
        write(Line(event: name, orientation: orientation, errorPoints: errorPoints))
    }

    func write(_ line: Line) {
        guard var data = try? encoder.encode(line) else { return }
        data.append(0x0A)
        queue.async { [url] in Self.append(data, to: url) }
    }

    private nonisolated static func append(_ data: Data, to url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }
}
#endif
