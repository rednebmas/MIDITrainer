import Combine
import Foundation

/// The lessons on this device, kept the same as the ones Memory Flash holds for the account.
final class LessonLibrary: ObservableObject {
    @Published private(set) var lessons: [LessonSummary]
    @Published private(set) var isRefreshing = false
    @Published private(set) var needsLogin = false
    @Published private(set) var couldNotRefresh = false
    /// The lesson open on screen. It is remembered, so an app that was closed on a lesson opens on it again.
    @Published var showing: LessonSummary? {
        didSet { defaults.set(showing?.id, forKey: Self.showingKey) }
    }

    private static let showingKey = "com.sambender.miditrainer.lessons.showing"

    let store: LessonStore
    private let remote: LessonRemote
    private let hasLogin: () async -> Bool
    private let defaults: UserDefaults
    private let refreshing = SharedRun()

    init(
        store: LessonStore = .live, remote: LessonRemote = MemoryFlashLessonRemote(),
        hasLogin: @escaping () async -> Bool = { await CardsAPIClient().hasStoredLogin() }, defaults: UserDefaults = .standard
    ) {
        self.store = store
        self.remote = remote
        self.hasLogin = hasLogin
        self.defaults = defaults
        lessons = store.summaries()
        showing = lessons.first { $0.id == defaults.string(forKey: Self.showingKey) }
    }

    var shelf: LessonShelf {
        LessonShelf(lessons: lessons, today: PracticeDay.identifier())
    }

    /// Asks Memory Flash what changed. A pull to refresh, the app coming to the front and a calendar link all
    /// call this; a call made while a refresh runs waits for it.
    func refresh() async {
        await refreshing.run { [weak self] in await self?.fetch() }
    }

    private func fetch() async {
        isRefreshing = true
        defer { isRefreshing = false }
        guard await hasLogin() else { return needsLogin = true }
        do {
            try await download()
            (needsLogin, couldNotRefresh) = (false, false)
        } catch CardsAPIClient.Failure.unauthorized {
            needsLogin = true
        } catch {
            couldNotRefresh = true
        }
        lessons = store.summaries()
    }

    /// Opens the lesson a calendar link names, fetching it first when it has not reached this device yet.
    func open(lessonId: String) async {
        if show(lessonId) { return }
        await refresh()
        _ = show(lessonId)
    }

    private func show(_ lessonId: String) -> Bool {
        guard let lesson = lessons.first(where: { $0.id == lessonId }) else { return false }
        showing = lesson
        return true
    }

    private func download() async throws {
        let listed = try await remote.lessons()
        let held = Dictionary(uniqueKeysWithValues: store.summaries().map { ($0.id, $0.hash) })
        for lesson in listed where held[lesson.id] != lesson.hash {
            try store.save(try await remote.lesson(lesson.id))
        }
        store.removeAll(except: Set(listed.map(\.id)))
    }
}
