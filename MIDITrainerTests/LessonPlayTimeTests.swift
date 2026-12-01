import XCTest
@testable import MIDITrainer

final class LessonPlayTimeTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    private func runs() -> PlayedRuns {
        var count = 0
        return PlayedRuns { count += 1; return "run-\(count)" }
    }

    func testKeysLessThanFourSecondsApartAreOneRunAndALongerRestIsNotCounted() {
        var runs = runs()
        XCTAssertNil(runs.key(at: at(0), on: "score-1"))
        XCTAssertNil(runs.key(at: at(3.9), on: "score-1"))
        XCTAssertNil(runs.key(at: at(7), on: "score-1"))
        let ended = runs.key(at: at(11), on: "score-1")
        XCTAssertEqual(ended?.seconds, 7)
        XCTAssertEqual(runs.current?.start, at(11))
        XCTAssertEqual(runs.current?.seconds, 0)
    }

    func testARestEndsTheRunWithNoKeyAfterIt() {
        var runs = runs()
        _ = runs.key(at: at(0), on: "free-play")
        _ = runs.key(at: at(2), on: "free-play")
        XCTAssertNil(runs.end(restingAt: at(5.9)), "still inside the rest")
        XCTAssertEqual(runs.end(restingAt: at(6))?.seconds, 2)
        XCTAssertNil(runs.current)
    }

    func testPressingPlayStartsARunForTheSectionAndTheGapGoesToWhatCameBefore() {
        var runs = runs()
        _ = runs.key(at: at(0), on: "free-play")
        let ended = runs.key(at: at(2), on: "score-1")
        XCTAssertEqual(ended?.targetId, "free-play")
        XCTAssertEqual(ended?.seconds, 2)
        XCTAssertEqual(runs.current?.targetId, "score-1")
    }

    func testAKeyStampedBeforeTheLastDoesNotShortenTheRun() {
        var runs = runs()
        _ = runs.key(at: at(0), on: "score-1")
        _ = runs.key(at: at(3), on: "score-1")
        _ = runs.key(at: at(2.99), on: "score-1")
        XCTAssertEqual(runs.current?.seconds, 3)
    }

    func testTimeIsAddedUpInAllBySectionAndByNight() {
        let time = LessonPlayTime([
            .init(targetId: "score-1", kind: .played, start: at(0), seconds: 60),
            .init(targetId: "free-play", kind: .played, start: at(100), seconds: 30),
            .init(targetId: "lesson", kind: .open, start: at(0), seconds: 600),
            .init(targetId: "score-1", kind: .section, start: at(0), seconds: 500),
            .init(targetId: "score-1", kind: .played, start: at(86_400), seconds: 45)
        ], calendar: calendar)
        XCTAssertEqual(time.played, 135, "time with a section playing is not time played")
        XCTAssertEqual(time.open, 600)
        XCTAssertEqual(time.byTarget, ["score-1": 105, "free-play": 30])
        XCTAssertEqual(time.nights.map(\.played), [90, 45])
        XCTAssertEqual(time.nights.map(\.open), [600, 0])
        XCTAssertEqual(time.playedNights, 2)
    }

    func testPlayingPastMidnightStaysOnTheSameNight() {
        let evening = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 23, minute: 50))!
        let lateNight = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 0, minute: 20))!
        let nextEvening = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 21))!
        let time = LessonPlayTime([
            .init(targetId: "score-1", kind: .played, start: evening, seconds: 60),
            .init(targetId: "score-1", kind: .played, start: lateNight, seconds: 60),
            .init(targetId: "score-1", kind: .played, start: nextEvening, seconds: 30)
        ], calendar: calendar)
        XCTAssertEqual(time.nights.map(\.played), [120, 30])
        XCTAssertEqual(time.played(onNightOf: lateNight, calendar: calendar), 120)
    }
}
