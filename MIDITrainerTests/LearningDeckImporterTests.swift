import XCTest
@testable import MIDITrainer

/// A deck file dropped in the app's Documents folder becomes the deck and is consumed.
final class LearningDeckImporterTests: XCTestCase {
    private var directory: URL!
    private var repository: LearningDeckRepository!
    private var importer: LearningDeckImporter!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("import_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        repository = LearningDeckRepository(db: LearningFixture.database())
        importer = LearningDeckImporter(directory: directory, repository: repository)
    }

    private var file: URL { directory.appendingPathComponent(LearningDeckImporter.fileName) }

    private func push(_ data: Data, writtenAt: Date) throws {
        try data.write(to: file)
        try FileManager.default.setAttributes([.modificationDate: writtenAt], ofItemAtPath: file.path)
    }

    private func status() throws -> LearningDeckImportStatus {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try Data(contentsOf: directory.appendingPathComponent(LearningDeckImporter.statusFileName))
        return try decoder.decode(LearningDeckImportStatus.self, from: data)
    }

    func testNoFileMeansNothingHappens() throws {
        XCTAssertFalse(importer.importPending(now: now))
        XCTAssertNil(try repository.latest())
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent(LearningDeckImporter.statusFileName).path))
    }

    func testWaitingFileBecomesTheDeckAndIsRemoved() throws {
        try LearningFixture.sampleData.write(to: file)

        XCTAssertTrue(importer.importPending(now: now))

        XCTAssertEqual(try repository.latest(), LearningFixture.sample)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "a consumed file can't replace a newer deck later")
        XCTAssertEqual(try status(), LearningDeckImportStatus(ok: true, at: now, songs: 2, phrases: 4, error: nil))
    }

    func testABadFileIsReportedAndLeavesTheDeckAlone() throws {
        try repository.replace(with: LearningFixture.sample, writtenAt: now)
        try Data(#"{"version": 1, "songs": [{"id": "s", "title": "S", "mode": "major", "phrases": []}]}"#.utf8).write(to: file)

        XCTAssertFalse(importer.importPending(now: now))

        XCTAssertEqual(try repository.latest(), LearningFixture.sample)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let reported = try status()
        XCTAssertFalse(reported.ok)
        XCTAssertEqual(reported.error, "Song 's' has no phrases")
    }

    func testAFileReadLateCannotReplaceADeckWrittenAfterIt() throws {
        let newer = LearningFixture.deck(noteCounts: [5])
        try repository.replace(with: newer, writtenAt: now)
        try push(LearningFixture.sampleData, writtenAt: now.addingTimeInterval(-3600))

        XCTAssertFalse(importer.importPending(now: now.addingTimeInterval(60)))

        XCTAssertEqual(try repository.latest(), newer)
        let reported = try status()
        XCTAssertFalse(reported.ok)
        XCTAssertEqual(reported.error, LearningDeckImporter.olderThanCurrentMessage)
    }

    func testAFileWrittenAfterTheCurrentDeckReplacesIt() throws {
        try repository.replace(with: LearningFixture.deck(noteCounts: [5]), writtenAt: now)
        try push(LearningFixture.sampleData, writtenAt: now.addingTimeInterval(3600))

        XCTAssertTrue(importer.importPending(now: now.addingTimeInterval(7200)))

        XCTAssertEqual(try repository.latest(), LearningFixture.sample)
    }

    func testTheStoreOffersAnImportedDeckToTheApp() throws {
        try LearningFixture.sampleData.write(to: file)

        let store = LearningDeckStore(repository: repository, directory: directory)
        XCTAssertEqual(store.library.entries.map(\.phrase.id), ["twinkle-01", "twinkle-02", "twinkle-03", "sample-minor-riff-01"])

        try push(Data(#"{"version": 1, "songs": []}"#.utf8), writtenAt: Date().addingTimeInterval(60))
        store.importPending()
        XCTAssertEqual(store.library, .empty)
    }
}
