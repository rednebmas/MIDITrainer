import Foundation

/// Sends this device's lesson results to Memory Flash, where the piano coach reads them, and takes in the
/// results his other device sent. Nothing is asked of the server when no login is stored.
actor LessonResultsSync {
    private static let batch = 200

    private let history: LessonHistoryRepository
    private let remote: LessonRemote
    private let hasLogin: @Sendable () async -> Bool
    private var isRunning = false

    init(
        history: LessonHistoryRepository, remote: LessonRemote = MemoryFlashLessonRemote(),
        hasLogin: @escaping @Sendable () async -> Bool = { await CardsAPIClient().hasStoredLogin() }
    ) {
        self.history = history
        self.remote = remote
        self.hasLogin = hasLogin
    }

    /// Returns true when another device's results arrived.
    @discardableResult
    func sync() async -> Bool {
        guard !isRunning, await hasLogin() else { return false }
        isRunning = true
        defer { isRunning = false }
        return (try? await exchange()) ?? false
    }

    private func exchange() async throws -> Bool {
        while case let waiting = try history.waitingForUpload(limit: Self.batch), !waiting.isEmpty {
            let stored = try await remote.upload(waiting)
            try history.markUploaded(stored)
            if stored.isEmpty { break }
        }
        var arrived = false
        while true {
            let cursor = try history.cursor()
            let page = try await remote.results(after: cursor)
            try history.merge(page.results, cursor: page.cursor)
            arrived = arrived || !page.results.isEmpty
            if page.results.isEmpty || page.cursor == cursor { return arrived }
        }
    }
}
