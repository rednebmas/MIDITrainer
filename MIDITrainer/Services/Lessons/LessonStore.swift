import Foundation

/// A lesson's files as Memory Flash hands them over.
nonisolated struct LessonDownload: Decodable, Sendable {
    struct File: Decodable, Sendable {
        let path: String
        let data: Data
    }

    let id: String
    let date: String
    let title: String
    let minutes: Int
    let pages: Int
    let hash: String
    let files: [File]

    var summary: LessonSummary {
        LessonSummary(id: id, date: date, title: title, minutes: minutes, pages: pages, hash: hash)
    }
}

/// The lessons kept on this device, one folder each, so they open with no network.
nonisolated struct LessonStore: Sendable {
    private static let summaryFile = "summary.json"
    private static let bundleFile = "lesson.json"

    let directory: URL

    static let live = LessonStore(directory: URL.applicationSupportDirectory.appending(path: "Lessons"))

    func summaries() -> [LessonSummary] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { summary(in: $0) }.sorted { $0.date < $1.date }
    }

    func bundle(_ id: String) -> LessonBundle? {
        decode(LessonBundle.self, folder(id).appending(path: Self.bundleFile)).flatMap {
            $0.version == LessonBundle.supportedVersion ? $0 : nil
        }
    }

    func file(_ path: String, ofLesson id: String) -> URL {
        folder(id).appending(path: path)
    }

    func script(_ path: String, ofLesson id: String) -> String? {
        try? String(contentsOf: file(path, ofLesson: id), encoding: .utf8)
    }

    /// Writes the whole lesson beside the old one, then swaps them, so a lesson is never half-written.
    func save(_ download: LessonDownload) throws {
        let manager = FileManager.default
        let fresh = directory.appending(path: ".\(download.id).incoming")
        try? manager.removeItem(at: fresh)
        try manager.createDirectory(at: fresh, withIntermediateDirectories: true)
        for file in download.files where Self.isSafe(file.path) {
            let target = fresh.appending(path: file.path)
            try manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try file.data.write(to: target)
        }
        try JSONEncoder().encode(download.summary).write(to: fresh.appending(path: Self.summaryFile))
        try? manager.removeItem(at: folder(download.id))
        try manager.moveItem(at: fresh, to: folder(download.id))
    }

    func removeAll(except kept: Set<String>) {
        for summary in summaries() where !kept.contains(summary.id) {
            try? FileManager.default.removeItem(at: folder(summary.id))
        }
    }

    private func folder(_ id: String) -> URL {
        directory.appending(path: id)
    }

    /// A folder copied in by hand has no summary, so one is read from its lesson.
    private func summary(in folder: URL) -> LessonSummary? {
        guard !folder.lastPathComponent.hasPrefix(".") else { return nil }
        if let stored = decode(LessonSummary.self, folder.appending(path: Self.summaryFile)) { return stored }
        return bundle(folder.lastPathComponent).map {
            LessonSummary(id: $0.id, date: $0.date, title: $0.title, minutes: $0.minutes, pages: $0.pages.count, hash: "")
        }
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ url: URL) -> Value? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private static func isSafe(_ path: String) -> Bool {
        !path.hasPrefix("/") && !path.split(separator: "/").contains("..")
    }
}
