import SQLite3
import XCTest
@testable import MIDITrainer

final class SingHarmonyRepositoryTests: XCTestCase {
    private func grade(center: Double) -> SungNoteGrade {
        let frames = (0..<200).map { PitchFrame(time: Double($0) * 0.01, midi: 45 + center / 100) }
        return SungNoteGrade(window: frames, targetMidi: 45)!
    }

    private func harmony(_ interval: HarmonyInterval, above: Bool = true) -> SingPrompt {
        SingPrompt(target: 57, harmony: HarmonyStep(target: 57, interval: interval, isAbove: above))
    }

    func testPerIntervalStatsAverageHeldNotesAndCountSkips() throws {
        let repository = SingResultRepository(db: try Database(path: NSTemporaryDirectory() + "harmony_\(UUID().uuidString).sqlite"))
        try repository.save(.held(grade(center: 10), secondsToHold: 2), prompt: harmony(.perfectFifth), drill: .harmony)
        try repository.save(.held(grade(center: -30), secondsToHold: 4), prompt: harmony(.perfectFifth, above: false), drill: .harmony)
        try repository.save(.skipped, prompt: harmony(.perfectFifth), drill: .harmony)
        try repository.save(.skipped, prompt: harmony(.minorSixth), drill: .harmony)
        try repository.save(.held(grade(center: 50), secondsToHold: 9), prompt: SingPrompt(target: 57), drill: .random)

        let stats = try repository.harmonyIntervalStats()
        XCTAssertEqual(stats.map(\.interval), [.perfectFifth, .minorSixth], "non-harmony rows are left out")
        let fifth = stats[0]
        XCTAssertEqual(fifth.attempts, 3)
        XCTAssertEqual(fifth.skipRate, 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(fifth.averageMissCents ?? 0, 20, accuracy: 0.5)
        XCTAssertEqual(fifth.averageSecondsToHold ?? 0, 3, accuracy: 1e-9)
        XCTAssertEqual(stats[1], HarmonyIntervalStats(interval: .minorSixth, attempts: 1, skips: 1, averageMissCents: nil, averageSecondsToHold: nil))
    }

    func testMigration16KeepsOldRowsAndStoresIntervalAndDirection() throws {
        let path = NSTemporaryDirectory() + "harmony_\(UUID().uuidString).sqlite"
        let old = try Database(path: path, migrations: Database.defaultMigrations.filter { $0.version <= 15 })
        try old.readWrite { handle in
            try Database.execute(statement: """
            INSERT INTO sing_result (outcome, drill, targetMidi, centerCents, zoneShare, secondsToHold, at)
            VALUES ('graded', 'random', 50, 12, 0.9, 1.5, \(Date().timeIntervalSince1970));
            """, db: handle)
        }
        let db = try Database(path: path)
        let repository = SingResultRepository(db: db)
        try repository.save(.held(grade(center: 5), secondsToHold: 1), prompt: harmony(.majorThird, above: false), drill: .harmony)

        let rows: [String] = try db.readWrite { handle in
            var statement: OpaquePointer?
            sqlite3_prepare_v2(handle, "SELECT drill, IFNULL(intervalSemitones, -1), IFNULL(direction, '-') FROM sing_result ORDER BY id;", -1, &statement, nil)
            defer { sqlite3_finalize(statement) }
            var rows: [String] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append("\(String(cString: sqlite3_column_text(statement, 0))) \(sqlite3_column_int(statement, 1)) \(String(cString: sqlite3_column_text(statement, 2)))")
            }
            return rows
        }
        XCTAssertEqual(rows, ["random -1 -", "harmony 4 below"])
        XCTAssertEqual(try repository.dailyProgress().last?.noteCount, 2)
    }
}
