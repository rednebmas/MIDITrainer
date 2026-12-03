import Foundation

/// Memory Flash's copy of what he wrote on his lessons, which keeps the newest change of each page.
nonisolated protocol LessonInkRemote: Sendable {
    func upload(_ page: LessonInkPage) async throws
    func ink(after cursor: String) async throws -> LessonInkListing
}

nonisolated struct LessonInkListing: Decodable, Sendable {
    let ink: [LessonInkPage]
    let cursor: String
}

nonisolated struct MemoryFlashLessonInkRemote: LessonInkRemote {
    private struct Upload: Encodable {
        let ink: [LessonInkPage]
    }

    private struct Receipt: Decodable {}

    func upload(_ page: LessonInkPage) async throws {
        _ = try await CardsAPIClient().post(Receipt.self, "lessons/ink", Upload(ink: [page]))
    }

    func ink(after cursor: String) async throws -> LessonInkListing {
        try await CardsAPIClient().get(LessonInkListing.self, "lessons/ink", query: [URLQueryItem(name: "after", value: cursor)])
    }
}

/// Sends the pages he wrote on here to Memory Flash, one at a time, and takes in what his other device wrote.
/// Nothing is asked of the server when no login is stored.
actor LessonInkSync {
    private let ink: LessonInkRepository
    private let remote: LessonInkRemote
    private let hasLogin: @Sendable () async -> Bool
    private var isRunning = false

    init(
        ink: LessonInkRepository, remote: LessonInkRemote = MemoryFlashLessonInkRemote(),
        hasLogin: @escaping @Sendable () async -> Bool = { await CardsAPIClient().hasStoredLogin() }
    ) {
        self.ink = ink
        self.remote = remote
        self.hasLogin = hasLogin
    }

    /// Returns the pages that changed here.
    func sync() async -> [LessonInkPage] {
        guard !isRunning, await hasLogin() else { return [] }
        isRunning = true
        defer { isRunning = false }
        try? await send()
        return (try? await receive()) ?? []
    }

    private func send() async throws {
        for page in try ink.waitingForUpload() {
            try await remote.upload(page)
            try ink.markUploaded(page)
        }
    }

    private func receive() async throws -> [LessonInkPage] {
        var taken: [LessonInkPage] = []
        while true {
            let cursor = try ink.cursor()
            let listing = try await remote.ink(after: cursor)
            taken += try ink.merge(listing.ink, cursor: listing.cursor)
            if listing.ink.isEmpty || listing.cursor == cursor { return taken }
        }
    }
}
