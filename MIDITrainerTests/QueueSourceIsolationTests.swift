import XCTest
@testable import MIDITrainer

/// Each melody source has its own queue: switching source keeps the other source's queue and
/// hides it until that source is chosen again.
final class QueueSourceIsolationTests: XCTestCase {
    private var db: Database!
    private var mistakeRepo: MistakeQueueRepository!
    private var fragmentRepo: FragmentQueueRepository!
    private var source: MelodySourceType = .billboard
    private var library = LearningLibrary.empty
    private let fragment = ExtractedFragment(fromDegree: .v, fromOctave: 4, toDegree: .i, toOctave: 5, intervalSemitones: 5)

    override func setUp() {
        super.setUp()
        db = LearningFixture.database()
        mistakeRepo = MistakeQueueRepository(db: db)
        fragmentRepo = FragmentQueueRepository(db: db)
        source = .billboard
    }

    private var settings: PracticeSettingsSnapshot {
        PracticeSettingsSnapshot(melodySourceType: source)
    }

    private func makeCoordinator(mode: SchedulerMode = .spacedMistakes) -> SchedulingCoordinator {
        SchedulingCoordinator(
            initialMode: mode,
            repository: mistakeRepo,
            fragmentRepository: fragmentRepo,
            statsRepository: StatsRepository(db: db),
            learningScheduler: LearningScheduler(
                repository: LearningProgressRepository(db: db),
                library: { [unowned self] in self.library }
            ),
            melodySource: { [unowned self] in self.source },
            onModeChange: { _ in }
        )
    }

    private func switchSource(_ coordinator: SchedulingCoordinator, to newSource: MelodySourceType) {
        source = newSource
        coordinator.melodySourceChanged()
    }

    private func miss(_ coordinator: SchedulingCoordinator, seed: UInt64) {
        _ = coordinator.nextQuestion(currentSettings: settings)
        coordinator.recordCompletion(seed: seed, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)
    }

    func testRepositoryLoadsAndClearsOneSourceAtATime() throws {
        _ = try mistakeRepo.insert(seed: 1, settings: PracticeSettingsSnapshot(melodySourceType: .billboard))
        _ = try mistakeRepo.insert(seed: 2, settings: PracticeSettingsSnapshot(melodySourceType: .pop909))

        XCTAssertEqual(try mistakeRepo.loadAll(source: .billboard).map(\.seed), [1])
        XCTAssertEqual(try mistakeRepo.loadAll(source: .pop909).map(\.seed), [2])
        XCTAssertEqual(try mistakeRepo.loadAll(source: .random).map(\.seed), [])
        XCTAssertEqual(try mistakeRepo.loadAll().map(\.seed), [1, 2])

        try mistakeRepo.deleteAll(source: .pop909)

        XCTAssertEqual(try mistakeRepo.loadAll().map(\.seed), [1])
        let removed = try db.readWrite { try SQLStatement("SELECT seed FROM mistake_clearance_event WHERE kind = 'removed';", $0).rows() }
        XCTAssertEqual(removed, [[.integer(2)]])
    }

    func testSwitchingSourceKeepsTheOtherSourcesQueue() throws {
        let coordinator = makeCoordinator()
        miss(coordinator, seed: 100)
        miss(coordinator, seed: 101)
        XCTAssertEqual(coordinator.pendingCount, 2)

        switchSource(coordinator, to: .pop909)
        XCTAssertEqual(coordinator.pendingCount, 0, "Pop starts with its own empty queue")
        miss(coordinator, seed: 200)
        XCTAssertEqual(coordinator.queueSnapshot.map(\.seed), [200])

        switchSource(coordinator, to: .billboard)
        XCTAssertEqual(coordinator.queueSnapshot.map(\.seed), [100, 101], "Billboard's queue is as it was left")
        XCTAssertEqual(try mistakeRepo.loadAll().count, 3)
    }

    func testReasksOnlyComeFromTheCurrentSourcesQueue() {
        let coordinator = makeCoordinator()
        miss(coordinator, seed: 100)
        switchSource(coordinator, to: .pop909)

        for seed in UInt64(300)..<310 {
            XCTAssertEqual(coordinator.nextQuestion(currentSettings: settings), .fresh(seed: nil))
            coordinator.recordCompletion(seed: seed, settings: settings, hadErrors: false, mistakeId: nil, sourceName: nil)
        }
    }

    func testClearingTheQueueOnlyClearsTheCurrentSource() throws {
        let coordinator = makeCoordinator()
        miss(coordinator, seed: 100)
        switchSource(coordinator, to: .pop909)
        miss(coordinator, seed: 200)

        coordinator.clearQueue()

        XCTAssertEqual(coordinator.pendingCount, 0)
        XCTAssertEqual(try mistakeRepo.loadAll().map(\.seed), [100])
    }

    func testDrillsFollowTheMelodyTheyCameFrom() throws {
        let billboard = try mistakeRepo.insert(seed: 1, settings: PracticeSettingsSnapshot(melodySourceType: .billboard))
        let pop = try mistakeRepo.insert(seed: 2, settings: PracticeSettingsSnapshot(melodySourceType: .pop909))
        let billboardDrill = try fragmentRepo.insert(fragment, parentMistakeId: billboard.id, sourceName: nil)
        let popDrill = try fragmentRepo.insert(fragment, parentMistakeId: pop.id, sourceName: nil)
        let looseDrill = try fragmentRepo.insert(fragment, parentMistakeId: nil, sourceName: nil)

        XCTAssertEqual(try fragmentRepo.loadAll(source: .billboard).map(\.id), [billboardDrill.id, looseDrill.id])
        XCTAssertEqual(try fragmentRepo.loadAll(source: .pop909).map(\.id), [popDrill.id, looseDrill.id])
        XCTAssertEqual(try fragmentRepo.loadAll().count, 3)

        let coordinator = makeCoordinator(mode: .adaptive)
        XCTAssertEqual(coordinator.pendingCount, 3, "Billboard: its melody, its drill and the loose drill")
        coordinator.clearQueue()

        XCTAssertEqual(try fragmentRepo.loadAll().map(\.id), [popDrill.id])
        XCTAssertEqual(try mistakeRepo.loadAll().map(\.seed), [2])
    }

    func testLearningRunsItsOwnScheduleAndLeavesTheOtherQueuesAlone() throws {
        library = LearningLibrary(deck: LearningFixture.deck(noteCounts: [4, 4]))
        source = .random
        let coordinator = makeCoordinator(mode: .adaptive)
        miss(coordinator, seed: 100)
        let otherRows = try mistakeRepo.loadAll().count
        XCTAssertEqual(otherRows, 1)

        switchSource(coordinator, to: .learning)
        let question = coordinator.nextQuestion(currentSettings: settings)
        let seed = try XCTUnwrap(question.seed)
        XCTAssertEqual(library.excerpt(for: seed)?.entry.phrase.id, "song-1")
        coordinator.recordCompletion(seed: seed, settings: settings, hadErrors: true, mistakeId: nil, sourceName: nil)

        XCTAssertEqual(coordinator.pendingCount, 1, "the missed phrase waits in Learning's own queue")
        XCTAssertNil(coordinator.adaptiveSnapshot)
        XCTAssertEqual(try mistakeRepo.loadAll().count, otherRows, "nothing from Learning lands in the mistake queue")

        coordinator.clearQueue()
        XCTAssertEqual(coordinator.pendingCount, 0)
        XCTAssertEqual(try mistakeRepo.loadAll().count, otherRows, "clearing Learning leaves the other queue")

        switchSource(coordinator, to: .random)
        XCTAssertEqual(coordinator.pendingCount, otherRows)
        XCTAssertNotNil(coordinator.adaptiveSnapshot)
    }

    func testLearningSeedsNeverShowUpAsWeaknessesForOtherSources() throws {
        let device = SyncTestDevice()
        try device.answerQuestion()
        try device.execute("UPDATE note_attempt SET isCorrect = 0; UPDATE melody_sequence SET sourceId = 'learning:p:0:4';")
        let stats = StatsRepository(db: device.db)
        let cMajor = PracticeSettingsSnapshot(allowedOctaves: [4], melodyLength: 4)

        XCTAssertEqual(try stats.topWeaknesses(for: cMajor).count, 0)

        try device.execute("UPDATE melody_sequence SET sourceId = 'billboard_1985_Song';")
        XCTAssertEqual(try stats.topWeaknesses(for: cMajor).count, 1)
    }
}
