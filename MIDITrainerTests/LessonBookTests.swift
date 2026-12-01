import XCTest
@testable import MIDITrainer

@MainActor
final class LessonBookTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-12-01")
    private var history: LessonHistoryRepository!

    private var verse: LessonSection { lesson.section("score-1")! }
    private var chorus: LessonSection { lesson.section("score-3")! }

    override func setUp() async throws {
        history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "book_\(UUID().uuidString).sqlite"))
    }

    private func book() -> LessonBook {
        LessonBook(lesson: lesson, history: history, sync: LessonResultsSync(history: history) { false }, device: "test")
    }

    private func cleanPass(covered: Int?, tempo: Int = 60) -> LessonPass {
        LessonPass(tempo: tempo, clickOn: true, share: 1, clean: true, offMs: 10, leadMs: 0, missedBars: [], metronome: nil, covered: covered)
    }

    func testTheNumberCoveredStartsWhereTheLessonPutsItAndHeChangesItForThatSectionOnly() {
        let book = book()
        XCTAssertEqual(book.covered(of: verse), 1)
        XCTAssertEqual(book.covered(of: chorus), 2)
        book.set(covered: 6, for: chorus)
        XCTAssertEqual(book.covered(of: chorus), 6)
        XCTAssertEqual(book.covered(of: verse), 1)
        XCTAssertEqual(self.book().covered(of: chorus), 6, "remembered when the lesson is opened again")
    }

    func testASectionHeNeverChangedKeepsFollowingTheLesson() throws {
        let book = book()
        book.set(tempo: 72, for: chorus)
        XCTAssertNil(try history.state(lessonId: lesson.id, sectionId: chorus.id)?.covered)
        XCTAssertEqual(book.covered(of: chorus), 2)
        book.set(covered: 4, for: chorus)
        book.set(tempo: 80, clickOn: false, for: chorus)
        XCTAssertEqual(book.covered(of: chorus), 4, "changing the tempo or the click leaves the number covered alone")
        XCTAssertEqual(book.tempo(of: chorus), 80)
    }

    func testTheNumberCoveredStaysBetweenNoneAndTwoFullBars() {
        let book = book()
        book.set(covered: 40, for: chorus)
        XCTAssertEqual(book.covered(of: chorus), 8)
        book.set(covered: -3, for: chorus)
        XCTAssertEqual(book.covered(of: chorus), 0)
    }

    func testASectionThatDoesNotHaveHimReadAheadHasNoNumber() {
        XCTAssertNil(book().covered(of: LessonFixtures.bundle("2026-11-29").section("score-1")!))
    }

    func testTheDotsAreForTheNumberCoveredHeIsOn() {
        let book = book()
        book.record(cleanPass(covered: 2), for: chorus)
        book.record(cleanPass(covered: 2), for: chorus)
        XCTAssertTrue(book.progress(of: chorus).isPassed)
        book.set(covered: 3, for: chorus)
        XCTAssertEqual(book.progress(of: chorus).filled, 0, "one more beat covered is a new mark to pass")
        XCTAssertEqual(book.passes(of: chorus).count, 2, "and every pass stays in the history")
        book.set(covered: 2, for: chorus)
        XCTAssertTrue(book.progress(of: chorus).isPassed)
    }

    func testAPartialPassIsKeptAndSentOnAndNeverCountsForTheSection() throws {
        let book = book()
        let bars = BarSelection(sectionId: chorus.id, from: 1, to: 4)
        let onBars = try XCTUnwrap(PartialPass(cleanPass(covered: 2, tempo: 97), bars: bars, leftAtBar: nil))
        let left = try XCTUnwrap(PartialPass(cleanPass(covered: 2, tempo: 97), bars: nil, leftAtBar: 3))
        book.record(onBars, for: chorus)
        book.record(onBars, for: chorus)
        book.record(left, for: chorus)
        XCTAssertEqual(book.passes(of: chorus), [])
        XCTAssertEqual(book.progress(of: chorus).filled, 0, "bars on repeat never count, nor does a run he left")
        XCTAssertEqual(book.tempo(of: chorus), chorus.tempo, "and they do not say what tempo he is on")
        let waiting = try history.waitingForUpload(limit: 10)
        XCTAssertEqual(waiting.map(\.kind), [.pass, .pass, .pass])
        XCTAssertEqual(waiting.compactMap(\.partial), [onBars, onBars, left])
        XCTAssertEqual(self.book().results.compactMap(\.partial).count, 3, "there when the lesson is opened again")
    }

    func testPlayedTimeIsKeptApartFromTimeWithTheSectionPlaying() throws {
        let book = book()
        let start = Date().addingTimeInterval(-60)
        book.openLesson()
        book.start(verse.id, kind: .section)
        book.played(at: start, on: verse.id)
        book.played(at: start.addingTimeInterval(3), on: verse.id)
        book.played(at: start.addingTimeInterval(5), on: verse.id)
        XCTAssertEqual(book.playTime().byTarget[verse.id], 5, "the run he is in counts before it ends")
        book.played(at: start.addingTimeInterval(20), on: LessonPlayTime.freePlay)
        book.stop(verse.id)
        let sectionSeconds = book.seconds(on: verse.id)
        book.stopEverything()
        XCTAssertEqual(book.seconds(on: verse.id), sectionSeconds, "played time is not added to the section's time")
        let again = self.book().playTime()
        XCTAssertEqual(again.byTarget, [verse.id: 5], "a run of one key adds nothing")
        XCTAssertEqual(again.played, 5)
        XCTAssertGreaterThan(again.open, 0)
        XCTAssertEqual(try history.stretches().filter { $0.stretch?.targetKind == .played }.count, 1)
    }
}
