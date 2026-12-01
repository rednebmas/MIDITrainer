import Combine
import XCTest
@testable import MIDITrainer

@MainActor
final class LessonPlaceTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-12-01")
    private let other = LessonFixtures.bundle("2026-11-29")
    private var history: LessonHistoryRepository!
    private var settings: SettingsStore!

    override func setUp() async throws {
        history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "place_\(UUID().uuidString).sqlite"))
        settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonPlaceTests-\(UUID().uuidString)")!)
    }

    private func book(_ lesson: LessonBundle) -> LessonBook {
        LessonBook(lesson: lesson, history: history, sync: LessonResultsSync(history: history) { false }, device: "test")
    }

    /// The lesson opened afresh, as after he went back to the list or the app was closed.
    private func open(_ lesson: LessonBundle) -> LessonPageModel {
        let metronome = LessonMetronome(midiService: MockMIDIService(), settingsStore: settings)
        let player = SectionPlayer(notes: Empty().eraseToAnyPublisher(), metronome: metronome, verifier: { _ in WrittenNotesVerifier() })
        return LessonPageModel(
            lesson: lesson, pages: LessonPages(url: URL(fileURLWithPath: "/no-such.pdf")), book: book(lesson), player: player,
            metronome: metronome, chat: nil, settingsStore: settings, connectedInputs: Empty().eraseToAnyPublisher(),
            tempoKeys: Empty().eraseToAnyPublisher()
        )
    }

    func testALessonHeNeverOpenedStartsOnItsFirstPageWithNothingOnRepeat() {
        let model = open(lesson)
        XCTAssertEqual(model.page, 1)
        XCTAssertNil(model.selection)
        XCTAssertEqual(model.focus?.id, "score-1")
    }

    func testTheBarsOnRepeatAndThePageAreThereWhenTheLessonOpensAgain() {
        let model = open(lesson)
        model.turn(by: 1)
        model.selection = BarSelection(sectionId: "score-2", from: 9, to: 12)
        let again = open(lesson)
        XCTAssertEqual(again.page, 2)
        XCTAssertEqual(again.selection, BarSelection(sectionId: "score-2", from: 9, to: 12))
        XCTAssertEqual(again.focus?.id, "score-2", "the tempo controls act on the section whose bars repeat")
    }

    func testBarsHeLetGoStayGone() {
        let model = open(lesson)
        model.selection = BarSelection(sectionId: "score-1", from: 3, to: 4)
        model.clearSelection()
        XCTAssertNil(open(lesson).selection)
    }

    func testEachLessonKeepsItsOwnPlace() {
        open(lesson).selection = BarSelection(sectionId: "score-1", from: 5, to: 8)
        let second = open(other)
        XCTAssertNil(second.selection)
        second.turn(by: 2)
        XCTAssertEqual(open(lesson).selection, BarSelection(sectionId: "score-1", from: 5, to: 8))
        XCTAssertEqual(open(lesson).page, 1)
        XCTAssertEqual(open(other).page, 3)
    }

    func testHowFarHeScrolledIsKeptOnceThePageComesToRest() async throws {
        let model = open(lesson)
        model.scrolled(to: 0.2)
        model.scrolled(to: 0.4)
        XCTAssertEqual(open(lesson).top, 0, "not while the page is still moving")
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertEqual(open(lesson).top, 0.4)
        model.page = 3
        XCTAssertEqual(open(lesson).top, 0.4, "a change of page keeps it too")
    }

    func testAPlaceTheLessonNoLongerHasFallsBackToWhatItDoesHave() {
        let far = LessonPlace(page: 7, bars: BarSelection(sectionId: "score-9", from: 1, to: 2), top: 0.5)
        XCTAssertEqual(far.fitted(to: lesson), LessonPlace(page: 3))
        let gone = LessonPlace(page: 2, bars: BarSelection(sectionId: "score-2", from: 40, to: 44), top: 0.5)
        XCTAssertEqual(gone.fitted(to: lesson), LessonPlace(page: 2, top: 0.5))
        let stands = LessonPlace(page: 2, bars: BarSelection(sectionId: "score-2", from: 9, to: 12), top: 3)
        XCTAssertEqual(stands.fitted(to: lesson), LessonPlace(page: 2, bars: stands.bars, top: 1))
    }
}
