import XCTest
@testable import MIDITrainer

final class LessonStorageTests: XCTestCase {
    private var history: LessonHistoryRepository!
    private var store: LessonStore!

    override func setUp() {
        history = LessonHistoryRepository(db: try! Database(path: NSTemporaryDirectory() + "lessons_\(UUID().uuidString).sqlite"))
        store = LessonStore(directory: URL.temporaryDirectory.appending(path: "lessons-\(UUID().uuidString)"))
    }

    private func pass(_ id: String, lesson: String = "2026-11-29", at seconds: Double = 1_800_000_000) -> LessonResult {
        let body = LessonPass(tempo: 60, clickOn: true, share: 1, clean: true, offMs: 12, leadMs: -3, missedBars: [], metronome: nil)
        return LessonResult(id: id, kind: .pass, lessonId: lesson, targetId: "score-1", at: Date(timeIntervalSince1970: seconds), device: "iPad", body)
    }

    private func stretch(_ id: String, seconds: Double) -> LessonResult {
        LessonResult(
            id: id, kind: .time, lessonId: "2026-11-29", targetId: "free-play", at: Date(timeIntervalSince1970: 1_800_000_000),
            device: "iPad", LessonStretch(seconds: seconds, targetKind: .timer)
        )
    }

    private func download(_ id: String, hash: String) -> LessonDownload {
        let bundle = try! JSONEncoder().encode(LessonFixtures.bundle("2026-12-07"))
        return try! JSONDecoder().decode(LessonDownload.self, from: JSONSerialization.data(withJSONObject: [
            "id": id, "date": id, "title": "Rhythm", "minutes": 20, "pages": 1, "hash": hash,
            "files": [
                ["path": "lesson.json", "data": bundle.base64EncodedString()],
                ["path": "verifiers/land-on-beat-one.js", "data": Data("function verify() {}".utf8).base64EncodedString()],
                ["path": "../escape.txt", "data": Data("no".utf8).base64EncodedString()]
            ]
        ]))
    }

    func testAnOlderDatabaseGainsTheLessonTablesAndKeepsItsHistory() throws {
        let path = NSTemporaryDirectory() + "lessons_upgrade_\(UUID().uuidString).sqlite"
        do {
            let older = try Database(path: path, migrations: Database.defaultMigrations.filter { $0.version < 20 })
            try older.readWrite { try Database.execute(statement: "INSERT INTO sing_result (drill, targetMidi, at) VALUES ('notes', 60, 1);", db: $0) }
        }
        let upgraded = try Database(path: path)
        let lessons = LessonHistoryRepository(db: upgraded)
        try lessons.save(pass("p1"))
        XCTAssertEqual(try lessons.results(forLesson: "2026-11-29").count, 1)
        XCTAssertEqual(try lessons.cursor(), "")
        XCTAssertEqual(try upgraded.readWrite { try SQLStatement("SELECT COUNT(*) FROM sing_result;", $0).rows() }[0][0].integer, 1)
        XCTAssertEqual(try upgraded.readWrite { try Database.userVersion(db: $0) }, Database.defaultMigrations.map(\.version).max())
    }

    func testADatabaseFromBeforePlacesWereKeptGainsThem() throws {
        let path = NSTemporaryDirectory() + "lessons_place_\(UUID().uuidString).sqlite"
        do {
            _ = try Database(path: path, migrations: Database.defaultMigrations.filter { $0.version < 22 })
        }
        let lessons = LessonHistoryRepository(db: try Database(path: path))
        XCTAssertNil(try lessons.place(lessonId: "2026-11-29"))
        let place = LessonPlace(page: 2, bars: BarSelection(sectionId: "score-4", from: 5, to: 8), top: 0.25)
        try lessons.setPlace(place, lessonId: "2026-11-29")
        XCTAssertEqual(try lessons.place(lessonId: "2026-11-29"), place)
        try lessons.setPlace(LessonPlace(page: 3), lessonId: "2026-11-29")
        XCTAssertEqual(try lessons.place(lessonId: "2026-11-29"), LessonPlace(page: 3), "bars he let go are gone")
        XCTAssertNil(try lessons.place(lessonId: "2026-12-01"))
    }

    func testADatabaseFromBeforeBeatsCouldBeSetKeepsEachSectionsTempoAndClick() throws {
        let path = NSTemporaryDirectory() + "lessons_covered_\(UUID().uuidString).sqlite"
        do {
            let older = try Database(path: path, migrations: Database.defaultMigrations.filter { $0.version < 21 })
            try older.readWrite { handle in
                let insert = "INSERT INTO lesson_section_state (lessonId, sectionId, tempo, clickOn) VALUES ('2026-11-29', 'score-1', 72, 0);"
                try Database.execute(statement: insert, db: handle)
            }
        }
        let lessons = LessonHistoryRepository(db: try Database(path: path))
        XCTAssertEqual(try lessons.state(lessonId: "2026-11-29", sectionId: "score-1"), .init(tempo: 72, clickOn: false, covered: nil))
        try lessons.setState(.init(tempo: 72, clickOn: false, covered: 4), lessonId: "2026-11-29", sectionId: "score-1")
        XCTAssertEqual(try lessons.state(lessonId: "2026-11-29", sectionId: "score-1")?.covered, 4)
    }

    func testADatabaseFromBeforeVoicingsKeepsEachSectionsSettingsAndGainsAVoicing() throws {
        let path = NSTemporaryDirectory() + "lessons_voicing_\(UUID().uuidString).sqlite"
        do {
            let older = try Database(path: path, migrations: Database.defaultMigrations.filter { $0.version < 23 })
            try older.readWrite { handle in
                let insert = "INSERT INTO lesson_section_state (lessonId, sectionId, tempo, clickOn, covered) VALUES ('2026-12-02', 'score-1', 64, 1, 2);"
                try Database.execute(statement: insert, db: handle)
            }
        }
        let lessons = LessonHistoryRepository(db: try Database(path: path))
        XCTAssertEqual(try lessons.state(lessonId: "2026-12-02", sectionId: "score-1"), .init(tempo: 64, clickOn: true, covered: 2))
        try lessons.setState(.init(tempo: 64, clickOn: true, covered: 2, voicing: "3rd and 5th"), lessonId: "2026-12-02", sectionId: "score-1")
        XCTAssertEqual(try lessons.state(lessonId: "2026-12-02", sectionId: "score-1")?.voicing, "3rd and 5th")
    }

    func testAPassIsKeptWithItsNumbers() throws {
        try history.save(pass("p1"))
        let stored = try history.results(forLesson: "2026-11-29")
        XCTAssertEqual(stored.map(\.id), ["p1"])
        XCTAssertEqual(stored.first?.pass?.offMs, 12)
        XCTAssertEqual(try history.results(forLesson: "2026-11-30"), [])
    }

    func testARunningStretchIsNotUploadedUntilItEnds() throws {
        try history.save(stretch("t1", seconds: 15), isOpen: true)
        XCTAssertEqual(try history.waitingForUpload(limit: 10), [])
        try history.save(stretch("t1", seconds: 40), isOpen: false)
        XCTAssertEqual(try history.waitingForUpload(limit: 10).first?.stretch?.seconds, 40)
    }

    func testAStretchLeftRunningByAClosedAppEndsWhereItGotTo() throws {
        try history.save(stretch("t1", seconds: 15), isOpen: true)
        try history.closeOpenStretches()
        XCTAssertEqual(try history.waitingForUpload(limit: 10).first?.stretch?.seconds, 15)
    }

    func testUploadedResultsAreNotSentAgain() throws {
        try history.save(pass("p1"))
        try history.save(pass("p2"))
        try history.markUploaded(["p1"])
        XCTAssertEqual(try history.waitingForUpload(limit: 10).map(\.id), ["p2"])
    }

    func testAnotherDevicesResultsAreTakenInOnce() throws {
        try history.save(pass("mine"))
        try history.merge([pass("mine"), pass("theirs", at: 1_800_000_100)], cursor: "abc")
        try history.merge([pass("theirs", at: 1_800_000_100)], cursor: "def")
        XCTAssertEqual(try history.results(forLesson: "2026-11-29").map(\.id), ["mine", "theirs"])
        XCTAssertEqual(try history.cursor(), "def")
        XCTAssertEqual(try history.waitingForUpload(limit: 10).map(\.id), ["mine"])
    }

    func testEachSectionRemembersItsTempoAndClick() throws {
        XCTAssertNil(try history.state(lessonId: "2026-11-29", sectionId: "score-1"))
        try history.setState(.init(tempo: 72, clickOn: false), lessonId: "2026-11-29", sectionId: "score-1")
        try history.setState(.init(tempo: 76, clickOn: true), lessonId: "2026-11-29", sectionId: "score-1")
        XCTAssertEqual(try history.state(lessonId: "2026-11-29", sectionId: "score-1"), .init(tempo: 76, clickOn: true))
    }

    func testEachSectionRemembersHowManyBeatsHeCovers() throws {
        try history.setState(.init(tempo: 66, clickOn: true, covered: 5), lessonId: "2026-12-01", sectionId: "score-1")
        XCTAssertEqual(try history.state(lessonId: "2026-12-01", sectionId: "score-1")?.covered, 5)
        try history.setState(.init(tempo: 66, clickOn: true, covered: 0), lessonId: "2026-12-01", sectionId: "score-1")
        XCTAssertEqual(try history.state(lessonId: "2026-12-01", sectionId: "score-1")?.covered, 0)
        XCTAssertNil(try history.state(lessonId: "2026-12-01", sectionId: "score-2"))
    }

    func testAResultTravelsToMemoryFlashWithItsTimeAsText() throws {
        let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(pass("p1"))) as? [String: Any]
        XCTAssertEqual(sent?["at"] as? String, "2027-01-15T08:00:00.000Z")
        XCTAssertEqual(sent?["kind"] as? String, "pass")
        let back = try JSONDecoder().decode(LessonResult.self, from: JSONEncoder().encode(pass("p1")))
        XCTAssertEqual(back, pass("p1"))
    }

    func testADownloadedLessonIsKeptWithItsScripts() throws {
        try store.save(download("2026-12-07", hash: "one"))
        XCTAssertEqual(store.summaries().map(\.hash), ["one"])
        XCTAssertEqual(store.bundle("2026-12-07")?.sections.count, 3)
        XCTAssertEqual(store.script("verifiers/land-on-beat-one.js", ofLesson: "2026-12-07"), "function verify() {}")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.directory.appending(path: "escape.txt").path))
    }

    func testANewerDownloadReplacesTheLessonAndOthersCanBeRemoved() throws {
        try store.save(download("2026-12-07", hash: "one"))
        try store.save(download("2026-12-07", hash: "two"))
        try store.save(download("2026-12-08", hash: "x"))
        XCTAssertEqual(store.summaries().map(\.hash), ["two", "x"])
        store.removeAll(except: ["2026-12-08"])
        XCTAssertEqual(store.summaries().map(\.id), ["2026-12-08"])
    }
}
