import Foundation

/// Memory Flash's side of lessons: the bundles the piano coach uploaded for this account, and the results sent back.
protocol LessonRemote: Sendable {
    func lessons() async throws -> [LessonSummary]
    func lesson(_ id: String) async throws -> LessonDownload
    /// Returns the ids the server now holds.
    func upload(_ results: [LessonResult]) async throws -> [String]
    func results(after cursor: String) async throws -> LessonResultPage
}

nonisolated struct LessonResultPage: Decodable, Sendable {
    let results: [LessonResult]
    let cursor: String
}

nonisolated struct MemoryFlashLessonRemote: LessonRemote {
    private struct Listing: Decodable {
        let lessons: [LessonSummary]
    }

    private struct Upload: Encodable {
        let results: [LessonResult]
    }

    private struct Receipt: Decodable {
        let ids: [String]
    }

    func lessons() async throws -> [LessonSummary] {
        try await CardsAPIClient().get(Listing.self, "lessons").lessons
    }

    func lesson(_ id: String) async throws -> LessonDownload {
        try await CardsAPIClient().get(LessonDownload.self, "lessons/\(id)")
    }

    func upload(_ results: [LessonResult]) async throws -> [String] {
        try await CardsAPIClient().post(Receipt.self, "lessons/results", Upload(results: results)).ids
    }

    func results(after cursor: String) async throws -> LessonResultPage {
        try await CardsAPIClient().get(LessonResultPage.self, "lessons/results", query: [URLQueryItem(name: "after", value: cursor)])
    }
}
