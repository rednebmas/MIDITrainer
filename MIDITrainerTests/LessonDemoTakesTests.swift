import Combine
import XCTest
@testable import MIDITrainer

/// A demo launch that asks for so many times through, on the first section of the 11-29 lesson: three bars of
/// four at 60, which two clean passes pass, to a click that makes no sound on a clock the test moves.
@MainActor
final class LessonDemoTakesTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-11-29")
    private let keys = PassthroughSubject<TimedNote, Never>()
    private let click = SilentClick()
    private var now = 100.0
    private var model: LessonPageModel!
    private var watching: AnyCancellable?

    private var section: LessonSection { lesson.section("score-1")! }
    private var written: [LessonNote] { section.notes.filter(\.isTarget) }

    override func setUp() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "takes_\(UUID().uuidString).sqlite"))
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonDemoTakesTests-\(UUID().uuidString)")!)
        model = LessonFixtures.page(
            lesson, history: history, settings: settings, notes: keys.eraseToAnyPublisher(), click: click, clock: { self.now }
        )
        model.arrive()
    }

    override func tearDown() async throws {
        watching = nil
        model.leave()
    }

    private func play(takes asked: String) throws -> LessonLoop {
        watching = try XCTUnwrap(LessonDemoTakes(["LESSON_DEMO_TAKES": asked])).watch(model)
        model.play(section)
        return try XCTUnwrap(click.loops.last)
    }

    private func strike(_ notes: [LessonNote], on loop: LessonLoop) {
        for note in notes {
            keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: loop.time(ofLoopBeat: note.beat)))
        }
    }

    func testTheRunEndsAfterTheTakeAskedForAndWhatCountedStaysLit() async throws {
        let loop = try play(takes: "1")
        strike(written, on: loop)
        await waitFor { self.model.player.run == nil }

        XCTAssertEqual(model.player.green, Set(written.map(\.id)))
        XCTAssertEqual(model.book.passes(of: section).count, 1, "one clean pass of the two the section asks for")
    }

    func testATimeThroughThatFallsShortIsATakeToo() async throws {
        let loop = try play(takes: "1")
        let played = written.filter { $0.bar < 3 }
        strike(played, on: loop)
        await waitFor { !self.model.player.green.isEmpty }
        now = loop.time(ofLoopBeat: 12.5)
        model.player.tick()

        XCTAssertNil(model.player.run)
        XCTAssertEqual(model.player.green, Set(played.map(\.id)))
        XCTAssertEqual(model.book.passes(of: section).map(\.clean), [false])
    }

    func testATimeThroughHeLeftPartwayIsNoTake() async throws {
        let loop = try play(takes: "1")
        strike(written.filter { $0.bar == 1 }, on: loop)
        await waitFor { !self.model.player.green.isEmpty }
        now = loop.time(ofLoopBeat: 5)
        model.player.retime(to: 70)

        XCTAssertNotNil(model.player.run)
    }

    func testItPlaysOnUntilTheLastOfThem() async throws {
        let loop = try play(takes: "2")
        strike(written.filter { $0.bar < 3 }, on: loop)
        await waitFor { !self.model.player.green.isEmpty }
        now = loop.time(ofLoopBeat: 12.5)
        model.player.tick()
        XCTAssertNotNil(model.player.run, "the first of two")

        strike(written.filter { $0.bar < 2 }, on: loop.delayed(byBeats: 12))
        await waitFor { self.model.player.green.count == 3 }
        now = loop.time(ofLoopBeat: 24.5)
        model.player.tick()

        XCTAssertNil(model.player.run)
        XCTAssertEqual(model.book.passes(of: section).count, 2)
    }

    func testNoneAskedForIsNothingToWatch() {
        XCTAssertNil(LessonDemoTakes([:]))
        XCTAssertNil(LessonDemoTakes(["LESSON_DEMO_TAKES": "0"]))
        XCTAssertNil(LessonDemoTakes(["LESSON_DEMO_TAKES": "some"]))
    }
}
