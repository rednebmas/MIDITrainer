import XCTest
@testable import MIDITrainer

final class OrderedPassTrackerTests: XCTestCase {
    private typealias Fixtures = LessonFixtures

    private let notes = [
        LessonFixtures.note("a", 60, 0, 1), LessonFixtures.note("b", 62, 1, 1), LessonFixtures.note("c", 64, 2, 1),
        LessonFixtures.note("d", 65, 3, 1), LessonFixtures.note("e", 67, 4, 2), LessonFixtures.note("f", 72, 4, 2)
    ]

    private func green(_ keys: [Int]) -> Set<String> {
        Set(WrittenNotesVerifier().verify(Fixtures.take(notes, keys.map { ($0, nil) }, clickOn: false)).green)
    }

    private func play(_ keys: [Int], on tracker: inout OrderedPassTracker) -> [OrderedPassTracker.Ended] {
        keys.compactMap { tracker.strike($0, green: green) }
    }

    func testAPassEndsWhenTheLastWrittenNotesArePlayed() {
        var tracker = OrderedPassTracker(targets: notes)
        XCTAssertEqual(play([60, 62, 64, 65, 67], on: &tracker), [])
        XCTAssertEqual(play([72], on: &tracker), [.pass([60, 62, 64, 65, 67, 72])])
        XCTAssertEqual(tracker.played, [])
    }

    func testOneHandAlonesPassEndsWhenThatHandsLastNotesArePlayed() {
        let hands = [
            Fixtures.note("a", 60, 0, 1), Fixtures.note("low", 48, 0, 1, staff: 1),
            Fixtures.note("low2", 50, 2, 1, staff: 1), Fixtures.note("b", 62, 3, 1)
        ]
        let green = { (keys: [Int]) in
            Set(WrittenNotesVerifier().verify(Fixtures.take(hands, keys.map { ($0, nil) }, clickOn: false)).green)
        }
        var left = OrderedPassTracker(targets: hands)
        XCTAssertEqual([48, 50].compactMap { left.strike($0, green: green) }, [.pass([48, 50])])
        var both = OrderedPassTracker(targets: hands)
        XCTAssertEqual([60, 48, 50].compactMap { both.strike($0, green: green) }, [], "the tune's last note is still to come")
        XCTAssertEqual(both.strike(62, green: green), .pass([60, 48, 50, 62]))
    }

    func testALastChordHeMissesPartOfStillEndsThePassOnTheNextKey() {
        var tracker = OrderedPassTracker(targets: notes)
        XCTAssertEqual(play([60, 62, 64, 65, 67], on: &tracker), [])
        XCTAssertEqual(tracker.stopped(green: green), .pass([60, 62, 64, 65, 67]))
        XCTAssertEqual(play([60], on: &tracker), [.pass([60, 62, 64, 65, 67])])
        XCTAssertEqual(tracker.played, [60])
    }

    func testStartingOverHandsBackTheRunHeLeftAndItIsNoPass() {
        var tracker = OrderedPassTracker(targets: notes)
        XCTAssertEqual(play([60, 62, 64, 61, 60, 62], on: &tracker), [])
        XCTAssertEqual(play([64], on: &tracker), [.left([60, 62, 64, 61])], "the opening notes again, with none skipped")
        XCTAssertEqual(tracker.played, [60, 62, 64])
        XCTAssertEqual(play([65, 67, 72], on: &tracker), [.pass([60, 62, 64, 65, 67, 72])])
    }

    func testAWrongKeyThatHappensToOpenTheSectionIsNotAStartOver() {
        var tracker = OrderedPassTracker(targets: notes)
        XCTAssertEqual(play([60, 62, 60, 64, 65, 67], on: &tracker), [])
        XCTAssertEqual(play([72], on: &tracker), [.pass([60, 62, 60, 64, 65, 67, 72])])
    }

    func testStoppedBeforeTheLastNotesHeLeftTheRunHeWasOn() {
        var tracker = OrderedPassTracker(targets: notes)
        XCTAssertNil(tracker.stopped(green: green), "he had played nothing")
        _ = play([60, 62], on: &tracker)
        XCTAssertEqual(tracker.stopped(green: green), .left([60, 62]))
    }

    func testStoppedRightAfterAPassHeLeftNothing() {
        var tracker = OrderedPassTracker(targets: notes)
        _ = play([60, 62, 64, 65, 67, 72], on: &tracker)
        XCTAssertNil(tracker.stopped(green: green))
    }
}
