/// Work that runs one at a time in a task of its own, which every caller waits on.
///
/// A caller being cancelled never cancels the work. SwiftUI cancels a pull to refresh when the view redraws,
/// and the work redraws it, so a request made inside the pull's own task was cancelled before it was sent.
/// A caller that arrives while the work runs waits for that run instead of returning at once.
final class SharedRun {
    private var running: Task<Void, Never>?

    func run(_ work: @escaping () async -> Void) async {
        if let running { return await running.value }
        let task = Task { await work() }
        running = task
        await task.value
        running = nil
    }
}
