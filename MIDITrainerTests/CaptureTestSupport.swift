import XCTest
@testable import MIDITrainer

extension CaptureStore {
    /// A store in a fresh temporary folder, with its two folders made.
    static func temporary() throws -> CaptureStore {
        let root = FileManager.default.temporaryDirectory.appending(path: "capture-\(UUID().uuidString)", directoryHint: .isDirectory)
        let store = CaptureStore(root: root)
        try store.prepare()
        return store
    }

    func records(in file: URL) throws -> [CaptureRecord] {
        CaptureCoding.records(in: try Data(contentsOf: file))
    }
}

enum CaptureFixture {
    static let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// A Bluetooth note-on `seconds` after the fixture's start.
    static func note(at seconds: TimeInterval, host: UInt64 = 0) -> CaptureRecord {
        .midi(source: "MD-BT01", transport: .bluetooth, host: host, bytes: [0x80, 0x80, 0x90, 60, 100], at: start.addingTimeInterval(seconds))
    }

    /// A finished session of `notes` notes, written through the real recorder, waiting in `pending`.
    @discardableResult
    static func finishedSession(in store: CaptureStore, notes: Int = 3, startingAt offset: TimeInterval = 0) -> URL {
        let recorder = CaptureRecorder(store: store, context: ["device": "Test iPad"])
        var finished: [URL] = []
        recorder.onFinished = { finished.append($0) }
        for index in 0..<notes { recorder.midi(note(at: offset + TimeInterval(index))) }
        recorder.endIfSilent(at: start.addingTimeInterval(offset + 10_000))
        return finished[0]
    }
}
