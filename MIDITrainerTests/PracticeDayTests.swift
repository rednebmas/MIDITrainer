import XCTest
@testable import MIDITrainer

final class PracticeDayTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    func testBefore4amBelongsToPreviousDay() {
        XCTAssertEqual(PracticeDay.identifier(for: date(2026, 8, 5, 3, 59, 59), calendar: calendar), "2026-08-04")
        XCTAssertEqual(PracticeDay.identifier(for: date(2026, 8, 5, 0, 0), calendar: calendar), "2026-08-04")
    }

    func testAfter4amBelongsToSameDay() {
        XCTAssertEqual(PracticeDay.identifier(for: date(2026, 8, 5, 4, 0), calendar: calendar), "2026-08-05")
        XCTAssertEqual(PracticeDay.identifier(for: date(2026, 8, 5, 23, 59), calendar: calendar), "2026-08-05")
    }

    func testStartOfCurrentPracticeDayIs4am() {
        let start = PracticeDay.startOfCurrentPracticeDay(now: date(2026, 8, 5, 2, 30), calendar: calendar)
        XCTAssertEqual(start, date(2026, 8, 4, 4, 0))
        let laterStart = PracticeDay.startOfCurrentPracticeDay(now: date(2026, 8, 5, 22, 0), calendar: calendar)
        XCTAssertEqual(laterStart, date(2026, 8, 5, 4, 0))
    }

    func testIdentifierStableOnDSTTransitionDay() {
        XCTAssertEqual(PracticeDay.identifier(for: date(2026, 3, 8, 3, 30), calendar: calendar), "2026-03-07")
        XCTAssertEqual(PracticeDay.identifier(for: date(2026, 3, 8, 4, 30), calendar: calendar), "2026-03-08")
    }

    func testDaysBetweenAcrossMonthBoundary() {
        XCTAssertEqual(PracticeDay.daysBetween("2026-07-30", "2026-08-02", calendar: calendar), 3)
        XCTAssertEqual(PracticeDay.daysBetween("2026-08-02", "2026-08-02", calendar: calendar), 0)
        XCTAssertNil(PracticeDay.daysBetween("garbage", "2026-08-02", calendar: calendar))
    }

    func testStreakEndingToday() {
        let played: Set<String> = ["2026-08-03", "2026-08-04", "2026-08-05"]
        XCTAssertEqual(PracticeDay.streak(playedDays: played, now: date(2026, 8, 5, 12, 0), calendar: calendar), 3)
    }

    func testStreakEndingYesterdayStillCounts() {
        let played: Set<String> = ["2026-08-03", "2026-08-04"]
        XCTAssertEqual(PracticeDay.streak(playedDays: played, now: date(2026, 8, 5, 12, 0), calendar: calendar), 2)
    }

    func testStreakBrokenByGap() {
        let played: Set<String> = ["2026-08-01", "2026-08-02", "2026-08-04"]
        XCTAssertEqual(PracticeDay.streak(playedDays: played, now: date(2026, 8, 5, 12, 0), calendar: calendar), 1)
        XCTAssertEqual(PracticeDay.streak(playedDays: played, now: date(2026, 8, 6, 12, 0), calendar: calendar), 0)
    }

    func testStreakEmpty() {
        XCTAssertEqual(PracticeDay.streak(playedDays: [], now: date(2026, 8, 5, 12, 0), calendar: calendar), 0)
    }

    func testTwoAmSessionCountsTowardPreviousDayStreak() {
        let played: Set<String> = ["2026-08-04"]
        XCTAssertEqual(PracticeDay.streak(playedDays: played, now: date(2026, 8, 5, 2, 0), calendar: calendar), 1)
    }
}
