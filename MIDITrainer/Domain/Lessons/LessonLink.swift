import Foundation

/// The link in a calendar event that opens a night's lesson: `miditrainer://lesson/2026-11-29`. Memory Flash's
/// page for the night, `https://mflash-api.riker.tech/lessons/open/2026-11-29`, hands over to that link; the
/// same address is understood here too.
nonisolated enum LessonLink {
    static let scheme = "miditrainer"

    static func lessonId(in url: URL) -> String? {
        let parts = url.pathComponents.filter { $0 != "/" }
        let isAppLink = url.scheme == scheme && url.host == "lesson" && parts.count == 1
        let isWebLink = url.scheme == "https" && parts.count == 3 && parts[0] == "lessons" && parts[1] == "open"
        guard isAppLink || isWebLink, let id = parts.last, isDate(id) else { return nil }
        return id
    }

    private static func isDate(_ text: String) -> Bool {
        text.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil
    }
}
