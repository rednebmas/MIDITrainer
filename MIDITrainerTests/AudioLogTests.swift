import XCTest
@testable import MIDITrainer

final class AudioLogTests: XCTestCase {
    private let file = FileManager.default.temporaryDirectory.appending(path: "audio-log-\(UUID().uuidString)/audio-log.txt")
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func tearDown() {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    func testLinesAreKeptInOrderWithTheirTimeAndOutliveTheAppThatWroteThem() {
        let log = AudioLog(file: file)
        log.note("engine started", at: start)
        log.note("interruption began", at: start.addingTimeInterval(1.5))

        XCTAssertEqual(log.text(), """
        2027-01-15T08:00:00.000Z engine started
        2027-01-15T08:00:01.500Z interruption began

        """)
        XCTAssertEqual(AudioLog(file: file).text(), log.text())
    }

    func testAFullLogDropsItsOlderHalfFromTheStartOfALine() {
        let log = AudioLog(file: file, limit: 400)
        for index in 0..<20 { log.note("event \(index)", at: start) }

        let lines = log.text().split(separator: "\n")
        XCTAssertLessThanOrEqual(log.text().utf8.count, 400)
        XCTAssertEqual(lines.last, "2027-01-15T08:00:00.000Z event 19")
        XCTAssertTrue(lines.allSatisfy { $0.hasPrefix("2027-01-15T08:00:00.000Z event ") }, "no line is cut in two")
        XCTAssertFalse(lines.contains("2027-01-15T08:00:00.000Z event 0"))
    }
}
