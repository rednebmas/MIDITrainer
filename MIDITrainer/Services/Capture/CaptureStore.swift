import Foundation

/// Where capture sessions live on the device: one file being written in `recording`, finished ones in `pending` until the server has them.
nonisolated struct CaptureStore: Sendable {
    static let live = CaptureStore(root: URL.applicationSupportDirectory.appending(path: "midi-capture", directoryHint: .isDirectory))

    let root: URL

    var recording: URL { root.appending(path: "recording", directoryHint: .isDirectory) }
    var pending: URL { root.appending(path: "pending", directoryHint: .isDirectory) }

    func prepare() throws {
        for folder in [recording, pending] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    /// A session left in `recording` belongs to a process that died; nothing will write to it again.
    func adoptOrphans() {
        for file in files(in: recording) { finish(file) }
    }

    @discardableResult
    func finish(_ file: URL) -> URL {
        let destination = pending.appending(path: file.lastPathComponent)
        try? FileManager.default.moveItem(at: file, to: destination)
        return destination
    }

    func pendingFiles() -> [URL] {
        files(in: pending)
    }

    func remove(_ file: URL) {
        try? FileManager.default.removeItem(at: file)
    }

    /// For an account that may not record: nothing written on this device is kept or sent.
    func removeAll() {
        (files(in: recording) + files(in: pending)).forEach(remove)
    }

    /// Drops the oldest finished sessions once they outgrow `limit`, so a device that never uploads can't fill up.
    func prune(keeping limit: Int) {
        var total = pendingFiles().reduce(0) { $0 + size(of: $1) }
        for file in pendingFiles() where total > limit {
            total -= size(of: file)
            remove(file)
        }
    }

    /// Oldest first: a session's file name starts with the time it began.
    private func files(in folder: URL) -> [URL] {
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return found.filter { $0.pathExtension == "jsonl" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func size(of file: URL) -> Int {
        (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }
}
