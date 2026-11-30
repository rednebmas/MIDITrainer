import XCTest
@testable import MIDITrainer

/// A new import replaces the deck: phrases that are gone lose their progress, phrases that
/// stay keep it, and all of it reaches the other device.
final class LearningDeckRepositoryTests: XCTestCase {
    private let twoSongs = LearningDeck(version: 1, songs: [
        LearningFixture.song("keep", noteCounts: [8, 8]),
        LearningFixture.song("drop", noteCounts: [8])
    ])
    private let oneSong = LearningDeck(version: 1, songs: [LearningFixture.song("keep", noteCounts: [8])])

    private func progress(_ phraseId: String) -> LearningProgress {
        LearningProgress(phraseId: phraseId, chainEnd: 4, chunkEnd: 4, gap: 0)
    }

    func testNewImportReplacesTheDeck() throws {
        let decks = LearningDeckRepository(db: LearningFixture.database())
        XCTAssertNil(try decks.latest())

        XCTAssertEqual(try decks.replace(with: twoSongs, writtenAt: Date(timeIntervalSince1970: 100)), .replaced)
        XCTAssertEqual(try decks.latest(), twoSongs)

        XCTAssertEqual(try decks.replace(with: oneSong, writtenAt: Date(timeIntervalSince1970: 200)), .replaced)
        XCTAssertEqual(try decks.latest(), oneSong)
    }

    func testADeckWrittenBeforeTheCurrentOneIsLeftOut() throws {
        let decks = LearningDeckRepository(db: LearningFixture.database())
        try decks.replace(with: oneSong, writtenAt: Date(timeIntervalSince1970: 200))

        XCTAssertEqual(try decks.replace(with: twoSongs, writtenAt: Date(timeIntervalSince1970: 100)), .olderThanCurrent)

        XCTAssertEqual(try decks.latest(), oneSong)
    }

    func testImportingTheSameDeckAgainChangesNothing() throws {
        let device = SyncTestDevice()
        let decks = LearningDeckRepository(db: device.db)
        try decks.replace(with: twoSongs)
        let stored = try device.query("SELECT id, writtenAt FROM learning_deck;")

        XCTAssertEqual(try decks.replace(with: twoSongs), .alreadyCurrent)

        XCTAssertEqual(try device.query("SELECT id, writtenAt FROM learning_deck;"), stored)
    }

    func testRemovedPhrasesLoseTheirProgressAndKeptPhrasesKeepIt() throws {
        let db = LearningFixture.database()
        let decks = LearningDeckRepository(db: db)
        let progressRepo = LearningProgressRepository(db: db)
        try decks.replace(with: twoSongs)
        for phraseId in ["keep-1", "keep-2", "drop-1"] {
            try progressRepo.recordAnswer(progress(phraseId))
        }

        try decks.replace(with: oneSong)

        let left = try progressRepo.loadAll()
        XCTAssertEqual(left.map(\.phraseId), ["keep-1"])
        XCTAssertEqual(left.first?.chainEnd, 4)
    }

    func testDeckAndProgressReachTheOtherDevice() throws {
        let (first, second) = try SyncTestDevice.pair()
        try LearningDeckRepository(db: first.db).replace(with: twoSongs)
        try LearningProgressRepository(db: first.db).recordAnswer(progress("keep-1"))

        try first.send(to: second)

        XCTAssertEqual(try LearningDeckRepository(db: second.db).latest(), twoSongs)
        XCTAssertEqual(try LearningProgressRepository(db: second.db).loadAll().map(\.phraseId), ["keep-1"])
    }

    func testANewerImportOnOneDeviceReplacesTheDeckAndPrunesProgressOnTheOther() throws {
        let (first, second) = try SyncTestDevice.pair()
        try LearningDeckRepository(db: first.db).replace(with: twoSongs, writtenAt: Date(timeIntervalSince1970: 1_800_000_000))
        try first.send(to: second)
        for phraseId in ["keep-1", "drop-1"] {
            try LearningProgressRepository(db: second.db).recordAnswer(progress(phraseId))
        }
        try second.send(to: first)

        try LearningDeckRepository(db: first.db).replace(with: oneSong, writtenAt: Date(timeIntervalSince1970: 1_800_000_100))
        try first.send(to: second)

        XCTAssertEqual(try LearningDeckRepository(db: second.db).latest(), oneSong)
        XCTAssertEqual(try second.count("learning_deck"), 1)
        XCTAssertEqual(try LearningProgressRepository(db: second.db).loadAll().map(\.phraseId), ["keep-1"])
    }

    func testBothDevicesAgreeOnHowLongAPhraseHasWaited() throws {
        let (first, second) = try SyncTestDevice.pair()
        var waiting = progress("keep-1")
        waiting.gap = 3
        try LearningProgressRepository(db: first.db).recordAnswer(waiting)
        try first.mistakes.incrementAllCounters()
        try first.send(to: second)
        try second.mistakes.incrementAllCounters()
        try second.send(to: first)

        XCTAssertEqual(try LearningProgressRepository(db: first.db).loadAll().map(\.questionsWaited), [2])
        XCTAssertEqual(try LearningProgressRepository(db: second.db).loadAll().map(\.questionsWaited), [2])
    }

    func testJoiningAnAccountKeepsEachPhrasesWait() throws {
        let device = SyncTestDevice()
        var waiting = progress("keep-1")
        waiting.gap = 3
        try LearningProgressRepository(db: device.db).recordAnswer(waiting)
        try device.mistakes.incrementAllCounters()

        try device.sync.enroll(generation: 1, device: 1, replacingLocalHistory: false)

        XCTAssertEqual(try LearningProgressRepository(db: device.db).loadAll().map(\.questionsWaited), [1])
    }
}
