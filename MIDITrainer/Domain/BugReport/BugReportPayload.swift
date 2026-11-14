import Foundation

nonisolated struct BugReportPayload: Encodable, Equatable {
    struct Image: Encodable, Equatable {
        let name: String
        let data: Data
    }

    let text: String
    let images: [Image]

    init?(text: String, screenshot: Data?, appInfo: String) {
        let description = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !description.isEmpty else { return nil }
        self.text = "\(description)\n\n\(appInfo)"
        images = screenshot.map { [Image(name: "screenshot.jpg", data: $0)] } ?? []
    }
}
