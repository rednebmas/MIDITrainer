import SQLite3
import XCTest
@testable import MIDITrainer

final class SingResultRepositoryTests: XCTestCase {
    private var path: String!
    private var db: Database!
    private var repository: SingResultRepository!

    override func setUp() {
        super.setUp()
        path = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        db = try! Database(path: path)
        repository = SingResultRepository(db: db)
    }

    private func rows() throws -> [String] {
        try db.readWrite { handle in
            var statement: OpaquePointer?
            sqlite3_prepare_v2(handle, "SELECT outcome, IFNULL(secondsToHold, -1), IFNULL(centerCents, -1) FROM sing_result ORDER BY id;", -1, &statement, nil)
            defer { sqlite3_finalize(statement) }
            var rows: [String] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                let outcome = String(cString: sqlite3_column_text(statement, 0))
                rows.append("\(outcome) \(Int(sqlite3_column_double(statement, 1).rounded())) \(Int(sqlite3_column_double(statement, 2).rounded()))")
            }
            return rows
        }
    }

    private func grade(center: Double) -> SungNoteGrade {
        let frames = (0..<200).map { PitchFrame(time: Double($0) * 0.01, midi: 45 + center / 100) }
        return SungNoteGrade(frames: frames, targetMidi: 45)!
    }

    func testDailyProgressAveragesAbsoluteMissPerPracticeDay() throws {
        let boundary = PracticeDay.startOfCurrentPracticeDay()
        try repository.save(.held(grade(center: 20), secondsToHold: 1.5), prompt: SingPrompt(target: 45), drill: .random, at: boundary.addingTimeInterval(60))
        try repository.save(.held(grade(center: -10), secondsToHold: 2.5), prompt: SingPrompt(target: 45), drill: .scale, at: boundary.addingTimeInterval(120))
        try repository.save(.held(grade(center: 40), secondsToHold: 4), prompt: SingPrompt(target: 45), drill: .random, at: boundary.addingTimeInterval(-60))

        let days = try repository.dailyProgress()
        XCTAssertEqual(days.map(\.noteCount), [1, 2], "oldest first; before 4am belongs to the previous day")
        XCTAssertEqual(days[0].averageMissCents, 40, accuracy: 0.5)
        XCTAssertEqual(days[1].averageMissCents, 15, accuracy: 0.5)
        XCTAssertEqual(days[1].averageWobbleCents ?? -1, 0, accuracy: 0.5)
        XCTAssertEqual(days[1].day, PracticeDay.date(fromIdentifier: PracticeDay.identifier()))
    }

    func testDailyProgressIsLimitedToRecentDays() throws {
        let now = Date()
        for day in 0..<20 {
            try repository.save(.held(grade(center: 5), secondsToHold: 1), prompt: SingPrompt(target: 45), drill: .random, at: now.addingTimeInterval(-Double(day) * 86_400))
        }
        XCTAssertEqual(try repository.dailyProgress(limit: 14).count, 14)
    }

    func testSkipsAreStoredButLeftOutOfProgress() throws {
        try repository.save(.held(grade(center: 10), secondsToHold: 3.4), prompt: SingPrompt(target: 45), drill: .random)
        try repository.save(.skipped, prompt: SingPrompt(target: 50), drill: .scale)
        XCTAssertEqual(try rows(), ["graded 3 10", "skipped -1 -1"])
        let today = try XCTUnwrap(try repository.dailyProgress().last)
        XCTAssertEqual(today.noteCount, 1)
        XCTAssertEqual(today.averageMissCents, 10, accuracy: 0.5)
    }

    func testMigration15KeepsExistingResultsAsGraded() throws {
        let oldPath = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        let throughV14 = Database.defaultMigrations.filter { $0.version <= 14 }
        let old = try Database(path: oldPath, migrations: throughV14)
        try old.readWrite { handle in
            try Database.execute(statement: """
            INSERT INTO sing_result (drill, targetMidi, centerCents, zoneShare, wobbleCents, at)
            VALUES ('held', 45, -12, 0.8, 30, \(Date().timeIntervalSince1970));
            """, db: handle)
        }
        db = try Database(path: oldPath)
        repository = SingResultRepository(db: db)
        XCTAssertEqual(try rows(), ["graded -1 -12"])
        XCTAssertEqual(try repository.dailyProgress().last?.averageWobbleCents ?? 0, 30, accuracy: 0.01)
        try repository.save(.skipped, prompt: SingPrompt(target: 45), drill: .random)
        XCTAssertEqual(try rows().count, 2)
    }

    func testRowsFromRetiredDrillsStillCountWithoutBeingDecoded() throws {
        try db.readWrite { handle in
            for drill in ["held", "jumps", "fromMemory"] {
                try Database.execute(statement: """
                INSERT INTO sing_result (outcome, drill, targetMidi, centerCents, zoneShare, wobbleCents, at)
                VALUES ('graded', '\(drill)', 45, 30, 0.5, 20, \(Date().timeIntervalSince1970));
                """, db: handle)
            }
        }
        try repository.save(.held(grade(center: 0), secondsToHold: 1), prompt: SingPrompt(target: 45), drill: .random)
        let today = try XCTUnwrap(try repository.dailyProgress().last)
        XCTAssertEqual(today.noteCount, 4)
        XCTAssertEqual(today.averageMissCents, 22.5, accuracy: 0.5)
    }
}
