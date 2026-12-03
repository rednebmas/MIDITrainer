import Combine
import XCTest
@testable import MIDITrainer

/// What the page keeps of each time through. Played with the click off, where the keys alone say when a time
/// through is over: bars 1 and 2 of the section are 62 64 67, 67 69 72, and bar 3 is 69 71 74.
@MainActor
final class LessonPassKeepingTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-11-29")
    private let keys = PassthroughSubject<TimedNote, Never>()
    private var model: LessonPageModel!

    private var section: LessonSection { lesson.section("score-1")! }
    private var firstTwoBars: BarSelection { BarSelection(sectionId: section.id, from: 1, to: 2) }
    private var partials: [PartialPass] { model.book.results.compactMap(\.partial) }

    override func setUp() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "keeping_\(UUID().uuidString).sqlite"))
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonPassKeepingTests-\(UUID().uuidString)")!)
        model = LessonFixtures.page(lesson, history: history, settings: settings, notes: keys.eraseToAnyPublisher())
        model.book.set(clickOn: false, for: section)
    }

    override func tearDown() async throws {
        model.leave()
    }

    private func strike(_ midis: [Int], until heard: @escaping () -> Bool) async {
        for midi in midis {
            keys.send(TimedNote(note: UInt8(midi), velocity: 80, time: HostClock.now()))
        }
        await waitFor(heard)
    }

    func testAPassOnBarsOnRepeatIsKeptWithItsBarsAndFillsNoDot() async {
        model.selection = firstTwoBars
        model.play(section)
        await strike([62, 64, 67, 67, 69, 72]) { self.partials.count == 1 }
        XCTAssertEqual(partials.first?.bars, PartialPass.Bars(from: 1, to: 2))
        XCTAssertNil(partials.first?.leftAtBar)
        XCTAssertEqual(partials.first?.pass.clean, true)
        XCTAssertEqual(partials.first?.pass.clickOn, false)
        XCTAssertEqual(model.book.passes(of: section), [])
        XCTAssertEqual(model.dots(of: section), SectionProgress(needed: 3, done: 1), "the dots show the streak, as they did")
        model.stop()
        XCTAssertEqual(model.dots(of: section).done, 0, "bars on repeat never count toward the section")
        XCTAssertEqual(partials.count, 1, "stopping between two times through leaves nothing more")
    }

    func testATimeThroughHeStopsPartwayIsKeptAsLeftAndIsNoPass() async {
        model.play(section)
        await strike([62, 64, 67]) { self.model.player.green.count >= 3 }
        model.stop()
        XCTAssertEqual(partials.map(\.leftAtBar), [2], "bar 1 was played, so the music was on bar 2")
        XCTAssertNil(partials.first?.bars)
        XCTAssertEqual(partials.first?.pass.clean, false)
        XCTAssertEqual(partials.first?.pass.missedBars, [], "he had not got to bars 2 and 3")
        XCTAssertEqual(partials.first?.pass.share ?? 0, 3.0 / 9, accuracy: 0.001)
        XCTAssertEqual(model.book.passes(of: section), [])
        XCTAssertEqual(model.dots(of: section).done, 0)
    }

    func testGoingBackToTheTopKeepsTheRunHeLeftAndLeavesTheStreakAlone() async {
        model.selection = firstTwoBars
        model.play(section)
        await strike([62, 64, 67, 67, 69, 72]) { self.partials.count == 1 }
        await strike([62, 64, 67, 61, 62, 64, 67]) { self.partials.count == 2 }
        XCTAssertEqual(partials.last?.leftAtBar, 2)
        XCTAssertEqual(partials.last?.bars, PartialPass.Bars(from: 1, to: 2))
        XCTAssertEqual(model.dots(of: section).done, 1, "a run he left is no pass, so the streak stands")
        await strike([67, 69, 72]) { self.partials.count == 3 }
        XCTAssertEqual(model.dots(of: section).done, 2)
        XCTAssertEqual(partials.map(\.pass.clean), [true, false, true])
    }

    func testAPassThroughTheWholeSectionIsKeptAsAPassAndIsTheLastOneHeCanAskAbout() async {
        model.play(section)
        await strike([62, 64, 67, 67, 69, 72, 69, 71, 74]) { self.model.book.passes(of: self.section).count == 1 }
        XCTAssertEqual(partials, [])
        XCTAssertEqual(model.book.passes(of: section).first?.clean, true)
        XCTAssertEqual(model.dots(of: section).done, 0, "with the click off nothing held it to the tempo")
        model.selection = firstTwoBars
        model.play(section)
        await strike([62, 64, 67, 67, 69, 72]) { self.partials.count == 1 }
        model.stop()
        XCTAssertEqual(model.questionContext.lastPass?.pass, model.book.passes(of: section).first, "not the bars on repeat")
        XCTAssertEqual(model.book.passes(of: section).count, 1)
    }
}
