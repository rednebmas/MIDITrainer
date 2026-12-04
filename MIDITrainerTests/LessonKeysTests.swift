import Combine
import XCTest
@testable import MIDITrainer

@MainActor
final class LessonKeysTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-12-01")
    private let keys = PassthroughSubject<LessonKey, Never>()
    private var model: LessonPageModel!

    override func setUp() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "keys_\(UUID().uuidString).sqlite"))
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonKeysTests-\(UUID().uuidString)")!)
        model = LessonFixtures.page(lesson, history: history, settings: settings, keys: keys.eraseToAnyPublisher())
        model.arrive()
    }

    override func tearDown() async throws {
        model.leave()
    }

    private func section(_ id: String) throws -> LessonSection {
        try XCTUnwrap(lesson.section(id))
    }

    func testThePlayKeyStartsAndStopsTheBarsOnRepeat() throws {
        model.play(try section("score-1"))
        model.stop()
        let bars = BarSelection(sectionId: "score-2", from: 9, to: 12)
        model.selection = bars
        keys.send(.play)
        XCTAssertEqual(model.runningSection?.id, "score-2")
        XCTAssertEqual(model.player.run?.selection, bars)
        keys.send(.play)
        XCTAssertNil(model.player.run)
    }

    func testWithNothingOnRepeatThePlayKeyStartsTheSectionHeLastPlayed() throws {
        model.play(try section("score-2"))
        model.stop()
        keys.send(.play)
        XCTAssertEqual(model.runningSection?.id, "score-2")
        XCTAssertNil(model.player.run?.selection)
        keys.send(.play)
        XCTAssertNil(model.runningSection)
    }

    func testThePlayKeyStopsWhateverIsPlaying() throws {
        model.selection = BarSelection(sectionId: "score-2", from: 9, to: 12)
        model.play(try section("score-1"))
        keys.send(.play)
        XCTAssertNil(model.runningSection, "a press while a section plays stops it rather than switching to the bars")
    }

    func testTheTempoKeysMoveTheTempoOfTheSectionHeIsOn() throws {
        let section = try section("score-1")
        let tempo = model.book.tempo(of: section)
        keys.send(.faster)
        XCTAssertEqual(model.book.tempo(of: section), tempo + LessonPageModel.tempoStep)
        keys.send(.slower)
        keys.send(.slower)
        XCTAssertEqual(model.book.tempo(of: section), tempo - LessonPageModel.tempoStep)
    }

    func testAPageHeLeftAnswersNoKeyEvenWhileSomethingStillHoldsIt() throws {
        model.play(try section("score-1"))
        model.leave()
        keys.send(.play)
        XCTAssertNil(model.runningSection)
        XCTAssertFalse(model.metronome.isFreeRunning, "on 2026-12-03 a page he had left started the click by itself beside the page he was on")
    }
}
