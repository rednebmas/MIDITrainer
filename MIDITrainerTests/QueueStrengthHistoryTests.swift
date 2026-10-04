import XCTest
@testable import MIDITrainer

final class QueueStrengthHistoryTests: XCTestCase {
    private var calendar: Calendar { .current }

    private func date(day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
    }

    private func event(
        mistakeId: Int64? = nil,
        seed: UInt64 = 1,
        at: Date,
        kind: MistakeClearanceEvent.Kind,
        clearanceAfter: Int? = nil
    ) -> MistakeClearanceEvent {
        MistakeClearanceEvent(
            mistakeId: mistakeId,
            seed: seed,
            at: at,
            kind: kind,
            clearanceAfter: clearanceAfter,
            clearanceUnit: 3,
            backfilled: false
        )
    }

    func testLadderArithmetic() {
        XCTAssertEqual(ClearanceLadder.passed(current: 3, unit: 3), 6)
        XCTAssertEqual(ClearanceLadder.failed(current: 9, unit: 3), 6)
        XCTAssertEqual(ClearanceLadder.failed(current: 3, unit: 3), 3)
        XCTAssertEqual(ClearanceLadder.failed(current: 4, unit: 3), 3)
    }

    func testEmptyEventsProduceNoPoints() {
        XCTAssertTrue(QueueStrengthHistory.dailyPoints(events: []).isEmpty)
    }

    func testSnapshotsEndOfEachDay() {
        let events = [
            event(mistakeId: 1, at: date(day: 1, hour: 10), kind: .queued, clearanceAfter: 3),
            event(mistakeId: 1, at: date(day: 1, hour: 11), kind: .pass, clearanceAfter: 6),
            event(mistakeId: 2, seed: 2, at: date(day: 3), kind: .queued, clearanceAfter: 3)
        ]
        let points = QueueStrengthHistory.dailyPoints(events: events, calendar: calendar)
        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].activeCount, 1)
        XCTAssertEqual(points[0].averageClearance, 6)
        XCTAssertEqual(points[1].activeCount, 2)
        XCTAssertEqual(points[1].averageClearance, 4.5)
    }

    func testRemovedDropsMemberFromAverage() {
        let events = [
            event(mistakeId: 1, at: date(day: 1), kind: .queued, clearanceAfter: 3),
            event(mistakeId: 2, seed: 2, at: date(day: 1), kind: .queued, clearanceAfter: 9),
            event(mistakeId: 1, at: date(day: 2), kind: .removed)
        ]
        let points = QueueStrengthHistory.dailyPoints(events: events, calendar: calendar)
        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].averageClearance, 6)
        XCTAssertEqual(points[1].activeCount, 1)
        XCTAssertEqual(points[1].averageClearance, 9)
    }

    func testBackfilledSeedAndLiveMistakeIdShareIdentityOnlyWhenIdsMatch() {
        let events = [
            event(mistakeId: 7, seed: 42, at: date(day: 1), kind: .queued, clearanceAfter: 3),
            event(mistakeId: 7, seed: 42, at: date(day: 2), kind: .pass, clearanceAfter: 6)
        ]
        let points = QueueStrengthHistory.dailyPoints(events: events, calendar: calendar)
        XCTAssertEqual(points.last?.activeCount, 1)
        XCTAssertEqual(points.last?.averageClearance, 6)
    }

    func testEarlyMorningCountsTowardPreviousPracticeDay() {
        let lateNight = calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 2))!
        let events = [
            event(mistakeId: 1, at: date(day: 1, hour: 22), kind: .queued, clearanceAfter: 3),
            event(mistakeId: 1, at: lateNight, kind: .pass, clearanceAfter: 6)
        ]
        let points = QueueStrengthHistory.dailyPoints(events: events, calendar: calendar)
        XCTAssertEqual(points.count, 1)
        XCTAssertEqual(points[0].averageClearance, 6)
    }
}
