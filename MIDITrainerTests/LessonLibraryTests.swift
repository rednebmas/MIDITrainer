import XCTest
@testable import MIDITrainer

@MainActor
final class LessonLibraryTests: XCTestCase {
    private final class Remote: LessonRemote, @unchecked Sendable {
        var listed: [LessonSummary] = []
        var fetched: [String] = []
        var uploaded: [[LessonResult]] = []
        var incoming: [LessonResult] = []
        var failure: Error?

        func lessons() async throws -> [LessonSummary] {
            try Task.checkCancellation()
            if let failure { throw failure }
            return listed
        }

        func lesson(_ id: String) async throws -> LessonDownload {
            fetched.append(id)
            let summary = listed.first { $0.id == id }!
            let bundle = try JSONEncoder().encode(LessonFixtures.bundle("2026-12-07"))
            return try JSONDecoder().decode(LessonDownload.self, from: JSONSerialization.data(withJSONObject: [
                "id": id, "date": summary.date, "title": summary.title, "minutes": 20, "pages": 1, "hash": summary.hash,
                "files": [["path": "lesson.json", "data": bundle.base64EncodedString()]]
            ]))
        }

        func upload(_ results: [LessonResult]) async throws -> [String] {
            uploaded.append(results)
            return results.map(\.id)
        }

        func results(after cursor: String) async throws -> LessonResultPage {
            defer { incoming = [] }
            return LessonResultPage(results: incoming, cursor: incoming.isEmpty ? cursor : "next")
        }
    }

    private let remote = Remote()
    private var store: LessonStore!
    private var defaults: UserDefaults!
    private var isLoggedIn = true

    override func setUp() async throws {
        store = LessonStore(directory: URL.temporaryDirectory.appending(path: "library-\(UUID().uuidString)"))
        defaults = UserDefaults(suiteName: "LessonLibraryTests-\(UUID().uuidString)")
    }

    private func library() -> LessonLibrary {
        LessonLibrary(store: store, remote: remote, hasLogin: { self.isLoggedIn }, defaults: defaults)
    }

    private func summary(_ id: String, hash: String = "h") -> LessonSummary {
        LessonSummary(id: id, date: id, title: "Lesson \(id)", minutes: 20, pages: 1, hash: hash)
    }

    func testRefreshingFetchesOnlyWhatChanged() async {
        remote.listed = [summary("2026-12-07"), summary("2026-12-08")]
        let library = library()
        await library.refresh()
        XCTAssertEqual(library.lessons.map(\.id), ["2026-12-07", "2026-12-08"])
        remote.listed = [summary("2026-12-07"), summary("2026-12-08", hash: "newer")]
        await library.refresh()
        XCTAssertEqual(remote.fetched, ["2026-12-07", "2026-12-08", "2026-12-08"])
        XCTAssertEqual(library.lessons.last?.hash, "newer")
    }

    func testAPullThatSwiftUICancelsStillFetches() async {
        remote.listed = [summary("2026-12-07")]
        let library = library()
        let pull = Task { await library.refresh() }
        pull.cancel()
        await pull.value
        XCTAssertEqual(library.lessons.map(\.id), ["2026-12-07"])
        XCTAssertFalse(library.couldNotRefresh)
    }

    func testAPullDuringARefreshWaitsForIt() async {
        remote.listed = [summary("2026-12-07")]
        let library = LessonLibrary(store: store, remote: remote, hasLogin: {
            await Task.yield()
            return true
        }, defaults: defaults)
        let arriving = Task { await library.refresh() }
        await Task.yield()
        await library.refresh()
        XCTAssertEqual(library.lessons.map(\.id), ["2026-12-07"])
        await arriving.value
    }

    func testALessonTheCoachRemovedLeavesTheDevice() async {
        remote.listed = [summary("2026-12-07"), summary("2026-12-08")]
        let library = library()
        await library.refresh()
        remote.listed = [summary("2026-12-08")]
        await library.refresh()
        XCTAssertEqual(library.lessons.map(\.id), ["2026-12-08"])
    }

    func testWithNoLoginNothingIsAskedOfTheServer() async {
        isLoggedIn = false
        remote.failure = CardsAPIClient.Failure.rejected(status: 500, message: nil)
        let library = library()
        await library.refresh()
        XCTAssertTrue(library.needsLogin)
        XCTAssertFalse(library.couldNotRefresh)
    }

    func testAFailedRefreshKeepsTheLessonsAlreadyHere() async {
        remote.listed = [summary("2026-12-07")]
        let library = library()
        await library.refresh()
        remote.failure = CardsAPIClient.Failure.rejected(status: 500, message: nil)
        await library.refresh()
        XCTAssertTrue(library.couldNotRefresh)
        XCTAssertEqual(library.lessons.map(\.id), ["2026-12-07"])
    }

    func testALinkOpensALessonThatHasNotArrivedYetByFetchingIt() async {
        let library = library()
        remote.listed = [summary("2026-12-07")]
        await library.open(lessonId: "2026-12-07")
        XCTAssertEqual(library.showing?.id, "2026-12-07")
        await library.open(lessonId: "2026-12-25")
        XCTAssertEqual(library.showing?.id, "2026-12-07")
    }

    func testAnAppClosedOnALessonOpensOnItAgain() async {
        remote.listed = [summary("2026-12-07"), summary("2026-12-08")]
        let first = library()
        await first.refresh()
        XCTAssertNil(library().showing, "nothing was open")
        first.showing = first.lessons.last
        XCTAssertEqual(library().showing?.id, "2026-12-08")
    }

    func testGoingBackToTheListIsRememberedToo() async {
        remote.listed = [summary("2026-12-07")]
        let first = library()
        await first.open(lessonId: "2026-12-07")
        first.showing = nil
        XCTAssertNil(library().showing)
    }

    func testALessonThatLeftTheDeviceIsNotOpened() async {
        remote.listed = [summary("2026-12-07")]
        let first = library()
        await first.open(lessonId: "2026-12-07")
        store.removeAll(except: [])
        XCTAssertNil(library().showing)
    }

    func testResultsGoUpAndTheOtherDevicesComeDown() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "sync_lessons_\(UUID().uuidString).sqlite"))
        let stretch = LessonStretch(seconds: 30, targetKind: .timer)
        let mine = LessonResult(id: "mine", kind: .time, lessonId: "2026-12-07", targetId: "free-play", at: Date(), device: "iPad", stretch)
        let theirs = LessonResult(id: "theirs", kind: .time, lessonId: "2026-12-07", targetId: "free-play", at: Date(), device: "iPhone", stretch)
        try history.save(mine)
        remote.incoming = [theirs]
        let sync = LessonResultsSync(history: history, remote: remote, hasLogin: { true })
        let arrived = await sync.sync()
        XCTAssertTrue(arrived)
        XCTAssertEqual(remote.uploaded.map { $0.map(\.id) }, [["mine"]])
        XCTAssertEqual(try history.waitingForUpload(limit: 10), [])
        XCTAssertEqual(Set(try history.results(forLesson: "2026-12-07").map(\.id)), ["mine", "theirs"])
        XCTAssertEqual(try history.cursor(), "next")
    }

    func testNothingIsSentWithNoLogin() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "sync_lessons_\(UUID().uuidString).sqlite"))
        let stretch = LessonStretch(seconds: 30, targetKind: .timer)
        try history.save(LessonResult(id: "mine", kind: .time, lessonId: "2026-12-07", targetId: "free-play", at: Date(), device: "iPad", stretch))
        let arrived = await LessonResultsSync(history: history, remote: remote, hasLogin: { false }).sync()
        XCTAssertFalse(arrived)
        XCTAssertTrue(remote.uploaded.isEmpty)
    }
}
