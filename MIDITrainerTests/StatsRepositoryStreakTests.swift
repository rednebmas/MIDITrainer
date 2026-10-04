import XCTest
@testable import MIDITrainer

final class StatsRepositoryStreakTests: XCTestCase {
    private var db: Database!
    private var stats: StatsRepository!

    override func setUp() {
        super.setUp()
        let path = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        db = try! Database(path: path)
        stats = StatsRepository(db: db)
    }

    private func insertSequence(createdAt: Date) throws {
        try db.readWrite { handle in
            try Database.execute(statement: """
            INSERT INTO melody_sequence (sessionId, settingsSnapshotId, seed, createdAt)
            VALUES (1, 1, 42, \(createdAt.timeIntervalSince1970));
            """, db: handle)
        }
    }

    func testPracticeDaysGroupByFourAmBoundary() throws {
        let boundary = PracticeDay.startOfCurrentPracticeDay()
        try insertSequence(createdAt: boundary.addingTimeInterval(3600))
        try insertSequence(createdAt: boundary.addingTimeInterval(7200))
        try insertSequence(createdAt: boundary.addingTimeInterval(-3600))
        try insertSequence(createdAt: boundary.addingTimeInterval(-86400 + 3600))

        let days = try stats.practiceDays()
        XCTAssertEqual(days.count, 2, "late-night rows group into the previous practice day; duplicates collapse")
        XCTAssertEqual(PracticeDay.streak(playedDays: days), 2)
    }

    func testEmptyHistoryHasNoStreak() throws {
        XCTAssertEqual(try stats.practiceDays(), [])
        XCTAssertEqual(PracticeDay.streak(playedDays: []), 0)
    }
}
