import XCTest
@testable import MIDITrainer

final class SingResultRepositoryTests: XCTestCase {
    private var repository: SingResultRepository!

    override func setUp() {
        super.setUp()
        let path = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        repository = SingResultRepository(db: try! Database(path: path))
    }

    private func grade(center: Double) -> SungNoteGrade {
        let frames = (0..<200).map { PitchFrame(time: Double($0) * 0.01, midi: 45 + center / 100) }
        return SungNoteGrade(frames: frames, targetMidi: 45)!
    }

    func testDailyProgressAveragesAbsoluteMissPerPracticeDay() throws {
        let boundary = PracticeDay.startOfCurrentPracticeDay()
        try repository.save(grade(center: 20), drill: .held, targetMidi: 45, at: boundary.addingTimeInterval(60))
        try repository.save(grade(center: -10), drill: .scale, targetMidi: 45, at: boundary.addingTimeInterval(120))
        try repository.save(grade(center: 40), drill: .held, targetMidi: 45, at: boundary.addingTimeInterval(-60))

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
            try repository.save(grade(center: 5), drill: .held, targetMidi: 45, at: now.addingTimeInterval(-Double(day) * 86_400))
        }
        XCTAssertEqual(try repository.dailyProgress(limit: 14).count, 14)
    }
}
