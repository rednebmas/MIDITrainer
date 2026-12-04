import XCTest
@testable import MIDITrainer

final class LessonInkTests: XCTestCase {
    /// Memory Flash as the tests need it: it keeps the newest change of each page and lists pages in the order
    /// they were stored.
    private actor Server: LessonInkRemote {
        private(set) var stored: [LessonInkPage] = []
        private(set) var uploads = 0

        func upload(_ page: LessonInkPage) {
            uploads += 1
            if let old = stored.first(where: { $0.lessonId == page.lessonId && $0.page == page.page }), old.changedAt >= page.changedAt {
                return
            }
            stored.removeAll { $0.lessonId == page.lessonId && $0.page == page.page }
            stored.append(page)
        }

        func ink(after cursor: String) -> LessonInkListing {
            let start = Int(cursor) ?? 0
            return LessonInkListing(ink: Array(stored.dropFirst(start)), cursor: String(max(start, stored.count)))
        }
    }

    private func repository() throws -> LessonInkRepository {
        LessonInkRepository(db: try Database(path: NSTemporaryDirectory() + "ink_\(UUID().uuidString).sqlite"))
    }

    private func page(_ number: Int, _ text: String, at seconds: Double, lesson: String = "2026-11-30") -> LessonInkPage {
        LessonInkPage(lessonId: lesson, page: number, drawing: Data(text.utf8), changedAt: Date(timeIntervalSince1970: seconds), device: "test")
    }

    func testAPageIsKeptAndWaitsToBeSentUntilMemoryFlashHasThatChange() throws {
        let ink = try repository()
        let first = page(1, "a", at: 100)
        try ink.save(first)
        XCTAssertEqual(try ink.pages(ofLesson: "2026-11-30"), [first])
        let second = page(1, "ab", at: 101)
        try ink.save(second)
        try ink.markUploaded(first)
        XCTAssertEqual(try ink.waitingForUpload(), [second], "a change made while the first was on its way is still waiting")
        try ink.markUploaded(second)
        XCTAssertEqual(try ink.waitingForUpload(), [])
    }

    func testTheNewestChangeOfAPageWinsWhetherOrNotItWasSent() throws {
        let ink = try repository()
        try ink.save(page(1, "mine", at: 200))
        try ink.save(page(2, "mine", at: 100))
        let taken = try ink.merge([page(1, "older", at: 150), page(2, "newer", at: 150), page(3, "new", at: 150)], cursor: "3")
        XCTAssertEqual(taken.map(\.page), [2, 3])
        XCTAssertEqual(try ink.pages(ofLesson: "2026-11-30").map { String(decoding: $0.drawing, as: UTF8.self) }, ["mine", "newer", "new"])
        XCTAssertEqual(try ink.waitingForUpload().map(\.page), [1], "a page taken in from Memory Flash is not sent back")
        XCTAssertEqual(try ink.cursor(), "3")
    }

    func testAPageComingBackAsItWasSentChangesNothing() throws {
        let ink = try repository()
        let mine = page(1, "mine", at: 100.1234)
        try ink.save(mine)
        XCTAssertEqual(try ink.merge([mine], cursor: "1"), [])
    }

    @MainActor
    func testTimesAreKeptToTheMillisecondAsMemoryFlashKeepsThem() throws {
        let sent = page(1, "a", at: 100.12345)
        XCTAssertEqual(sent.changedAt.timeIntervalSince1970, 100.123, accuracy: 0.0000001)
        let back = try CardsAPIClient.decoder.decode(LessonInkPage.self, from: JSONEncoder().encode(sent))
        XCTAssertEqual(back, sent)
    }

    func testWhatOneDeviceWritesReachesTheOther() async throws {
        let server = Server()
        let ipad = try repository(), iphone = try repository()
        try ipad.save(page(1, "fingering", at: 100))
        _ = await LessonInkSync(ink: ipad, remote: server) { true }.sync()
        let arrived = await LessonInkSync(ink: iphone, remote: server) { true }.sync()
        XCTAssertEqual(arrived.map(\.page), [1])
        XCTAssertEqual(try iphone.pages(ofLesson: "2026-11-30").map(\.drawing), [Data("fingering".utf8)])
        XCTAssertEqual(try ipad.waitingForUpload(), [])
        let again = await LessonInkSync(ink: iphone, remote: server) { true }.sync()
        XCTAssertEqual(again, [], "nothing new the second time")
    }

    func testNothingIsSentWithNoLoginStored() async throws {
        let server = Server()
        let ink = try repository()
        try ink.save(page(1, "a", at: 100))
        _ = await LessonInkSync(ink: ink, remote: server) { false }.sync()
        let uploads = await server.uploads
        XCTAssertEqual(uploads, 0)
        XCTAssertEqual(try ink.waitingForUpload().count, 1)
    }

    @MainActor
    func testUndoPutsThePageBackAsItWasAndKeepsThat() throws {
        let ink = try repository()
        let pencil = LessonPencil(lessonId: "2026-11-30", repository: ink, device: "test")
        pencil.keep(Data("1".utf8), onPage: 2)
        pencil.keep(Data("12".utf8), onPage: 2)
        XCTAssertFalse(pencil.canUndo(onPage: 1))
        pencil.undo(onPage: 2)
        XCTAssertEqual(pencil.drawing(onPage: 2)?.drawing, Data("1".utf8))
        pencil.undo(onPage: 2)
        XCTAssertEqual(pencil.drawing(onPage: 2)?.drawing, Data(), "back to a page with nothing on it")
        XCTAssertFalse(pencil.canUndo(onPage: 2))
        let reopened = LessonPencil(lessonId: "2026-11-30", repository: ink, device: "test")
        XCTAssertEqual(reopened.drawing(onPage: 2)?.drawing, Data())
    }

    @MainActor
    func testAColorAndTheEraserAreOneAtATime() {
        let pencil = LessonPencil()
        pencil.toggleEraser()
        XCTAssertTrue(pencil.isErasing)
        pencil.pick(.blue)
        XCTAssertEqual(pencil.ink, .blue)
        XCTAssertFalse(pencil.isErasing, "picking a color puts the eraser down")
        pencil.toggleEraser()
        pencil.toggleEraser()
        XCTAssertEqual(pencil.ink, .blue, "the eraser leaves the color as it was")
    }
}
