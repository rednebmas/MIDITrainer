import XCTest
@testable import MIDITrainer

/// The press of play a demo launch asks for, on the first section of the 11-29 lesson: three bars of four,
/// at 60 unless he changes it, to a click that makes no sound.
@MainActor
final class LessonDemoPressTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-11-29")
    private var model: LessonPageModel!

    private var section: LessonSection { lesson.section("score-1")! }

    override func setUp() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "press_\(UUID().uuidString).sqlite"))
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonDemoPressTests-\(UUID().uuidString)")!)
        model = LessonFixtures.page(lesson, history: history, settings: settings, click: SilentClick())
        model.arrive()
    }

    override func tearDown() async throws {
        model.leave()
    }

    private func press(_ asked: [String: String] = [:]) throws {
        let environment = ["LESSON_DEMO_PLAY": "score-1"].merging(asked) { $1 }
        try XCTUnwrap(LessonDemoPress(environment, lesson: lesson)).press(on: model)
    }

    func testItPlaysTheSectionAsHeLeftIt() throws {
        try press()

        XCTAssertEqual(model.player.run?.section.id, "score-1")
        XCTAssertEqual(model.player.run?.tempo, 60)
        XCTAssertEqual(model.player.run?.clickOn, true)
        XCTAssertNil(model.player.run?.selection)
    }

    func testATempoAskedForIsTheSectionsBeforePlayIsPressed() throws {
        try press(["LESSON_DEMO_TEMPO": "72"])

        XCTAssertEqual(model.player.run?.tempo, 72)
        XCTAssertEqual(model.book.tempo(of: section), 72)
    }

    func testATempoNoSectionIsPlayedAtIsLeftOut() throws {
        try press(["LESSON_DEMO_TEMPO": "999"])

        XCTAssertEqual(model.player.run?.tempo, 60)
    }

    func testTheBarsAskedForAreOnRepeat() throws {
        try press(["LESSON_DEMO_BARS": "2-3"])

        XCTAssertEqual(model.player.run?.selection, BarSelection(sectionId: "score-1", from: 2, to: 3))
    }

    func testTheClickIsOffWhenAskedFor() throws {
        try press(["LESSON_DEMO_CLICK": "off"])

        XCTAssertEqual(model.player.run?.clickOn, false)
    }

    func testASectionTheLessonLacksIsNoPress() {
        XCTAssertNil(LessonDemoPress(["LESSON_DEMO_PLAY": "score-99"], lesson: lesson))
        XCTAssertNil(LessonDemoPress([:], lesson: lesson))
    }
}
