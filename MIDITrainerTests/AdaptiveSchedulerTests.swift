import XCTest
@testable import MIDITrainer

final class AdaptiveSchedulerTests: XCTestCase {
    private var db: Database!
    private var mistakeRepo: MistakeQueueRepository!
    private var fragmentRepo: FragmentQueueRepository!
    private var immediateDrills = false
    private var resetSiblingsOnMiss = false
    private var settings = PracticeSettingsSnapshot(melodySourceType: .random)

    override func setUp() {
        super.setUp()
        let path = NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite"
        db = try! Database(path: path)
        mistakeRepo = MistakeQueueRepository(db: db)
        fragmentRepo = FragmentQueueRepository(db: db)
        immediateDrills = false
        resetSiblingsOnMiss = false
    }

    private func makeScheduler(minPasses: Int = 1) -> AdaptiveScheduler {
        AdaptiveScheduler(
            mistakeRepository: mistakeRepo,
            fragmentQueue: AdaptiveFragmentQueue(
                repository: fragmentRepo,
                octaveMatters: { true },
                resetSiblingsOnMiss: { [unowned self] in self.resetSiblingsOnMiss }
            ),
            statsRepository: StatsRepository(db: db),
            targetAccuracy: { 0.70 },
            clearance: { 3 },
            minPasses: { minPasses },
            immediateDrills: { [unowned self] in self.immediateDrills }
        )
    }

    private func report(
        _ question: AskedQuestion,
        seed: UInt64? = nil,
        notes: [UInt8],
        failed: Set<Int> = [],
        sourceName: String? = nil
    ) -> CompletionReport {
        CompletionReport(
            seed: seed,
            settings: settings,
            hadErrors: !failed.isEmpty,
            question: question,
            sourceName: sourceName,
            notes: notes,
            firstAttemptFailedIndices: failed
        )
    }

    private func passFresh(_ scheduler: AdaptiveScheduler, seed: UInt64) {
        scheduler.record(report(.fresh, seed: seed, notes: [60, 62, 64]))
    }

    // MARK: - Cold start

    func testColdStartServesSeededFreshQuestion() {
        let scheduler = makeScheduler()
        guard case .fresh(let seed) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected fresh question")
        }
        XCTAssertNotNil(seed, "adaptive fresh questions carry a difficulty-targeted seed")
    }

    // MARK: - Failure queues parent + fragments

    func testFailedFreshMelodyQueuesParentAndFragment() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67], failed: [1], sourceName: "Dark Horse"))

        XCTAssertEqual(scheduler.queueSnapshot.count, 1)
        XCTAssertEqual(scheduler.queueSnapshot[0].seed, 100)
        XCTAssertEqual(scheduler.pendingCount, 4, "one melody + three fragment variations")
        XCTAssertEqual(scheduler.debugSnapshot.fragments.count, 3, "missed interval plus target up/down")
        XCTAssertEqual(scheduler.debugSnapshot.gatedParentIds, [scheduler.queueSnapshot[0].id])
    }

    func testIndexZeroOnlyFailureQueuesUngatedParent() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67], failed: [0]))

        XCTAssertEqual(scheduler.queueSnapshot.count, 1)
        XCTAssertTrue(scheduler.debugSnapshot.fragments.isEmpty)

        for seed in UInt64(200)...202 {
            passFresh(scheduler, seed: seed)
        }
        guard case .reask(let seed, _, _) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Ungated parent should rescue after base clearance")
        }
        XCTAssertEqual(seed, 100)
    }

    // MARK: - Immediate drills toggle

    func testImmediateDrillsServeEveryVariationInRandomOrderWhenEnabled() {
        immediateDrills = true
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67, 72], failed: [1, 3]))

        // Each miss expands to original + target-up + target-down. Serving
        // order is shuffled so the variations can't be memorized, so assert the
        // full set is drilled rather than a fixed sequence.
        let expected: Set<[UInt8]> = [
            [60, 64], [60, 65], [60, 62],
            [67, 72], [67, 74], [67, 71],
        ]
        var served: Set<[UInt8]> = []
        for _ in expected {
            guard case .fragment(let drill) = scheduler.nextQuestion(currentSettings: settings) else {
                return XCTFail("Expected immediate drill")
            }
            served.insert(drill.midiNotes)
            scheduler.record(report(.fragment(fragmentId: drill.fragmentId), notes: drill.midiNotes))
        }
        XCTAssertEqual(served, expected)
    }

    func testNoImmediateDrillWhenDisabled() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67], failed: [1]))

        guard case .fresh = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Fragment is not yet due and parent is gated — expected fresh")
        }
    }

    // MARK: - Full lifecycle: spacing, streak, rescue

    func testFragmentSpacingStreakAndRescueLifecycle() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67], failed: [1], sourceName: "Dark Horse"))
        let parentId = scheduler.queueSnapshot[0].id
        XCTAssertFalse(scheduler.debugSnapshot.fragments.isEmpty, "missed interval gates the melody behind drills")

        var freshSeed: UInt64 = 200
        var questionsAsked = 0
        var rescued = false

        while !rescued {
            questionsAsked += 1
            XCTAssertLessThan(questionsAsked, 100, "lifecycle should converge")
            switch scheduler.nextQuestion(currentSettings: settings) {
            case .fragment(let drill):
                XCTAssertEqual(drill.midiNotes.first, 60, "every variation keeps the fixed start note C4")
                XCTAssertFalse(scheduler.debugSnapshot.fragments.isEmpty, "parent stays gated while any fragment is open")
                scheduler.record(report(.fragment(fragmentId: drill.fragmentId), notes: drill.midiNotes))
            case .fresh:
                passFresh(scheduler, seed: freshSeed)
                freshSeed += 1
            case .reask(let seed, _, let mistakeId):
                XCTAssertEqual(seed, 100)
                XCTAssertEqual(mistakeId, parentId)
                XCTAssertTrue(scheduler.debugSnapshot.fragments.isEmpty, "rescue only after every variation clears")
                scheduler.record(report(.reask(mistakeId: mistakeId), seed: 100, notes: [60, 64, 67]))
                rescued = true
            }
        }

        XCTAssertEqual(scheduler.pendingCount, 0, "passing the rescue is the only way out of the queue")
    }

    func testFailedFragmentResetsStreak() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64], failed: [1]))
        let fragmentId = scheduler.debugSnapshot.fragments[0].id

        scheduler.record(report(.fragment(fragmentId: fragmentId), notes: [60, 64]))
        XCTAssertEqual(scheduler.debugSnapshot.fragments[0].consecutiveCorrect, 1)

        scheduler.record(report(.fragment(fragmentId: fragmentId), notes: [60, 64], failed: [1]))
        XCTAssertEqual(scheduler.debugSnapshot.fragments[0].consecutiveCorrect, 0)
        XCTAssertEqual(scheduler.debugSnapshot.fragments[0].totalFailures, 2)
    }

    // MARK: - Sibling reset on miss

    func testMissedVariationResetsSiblingStreaksWhenEnabled() {
        resetSiblingsOnMiss = true
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64], failed: [1]))
        let group = scheduler.debugSnapshot.fragments
        XCTAssertEqual(group.count, 3)

        scheduler.record(report(.fragment(fragmentId: group[0].id), notes: [60, 64]))
        scheduler.record(report(.fragment(fragmentId: group[1].id), notes: [60, 65]))
        scheduler.record(report(.fragment(fragmentId: group[2].id), notes: [60, 62], failed: [1]))

        for fragment in scheduler.debugSnapshot.fragments {
            XCTAssertEqual(fragment.consecutiveCorrect, 0, "a miss on any variation resets the whole group")
        }
    }

    func testMissedVariationLeavesSiblingStreaksWhenDisabled() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64], failed: [1]))
        let group = scheduler.debugSnapshot.fragments

        scheduler.record(report(.fragment(fragmentId: group[0].id), notes: [60, 64]))
        scheduler.record(report(.fragment(fragmentId: group[2].id), notes: [60, 62], failed: [1]))

        let survivor = scheduler.debugSnapshot.fragments.first { $0.id == group[0].id }
        XCTAssertEqual(survivor?.consecutiveCorrect, 1, "siblings keep their streaks when the setting is off")
    }

    func testMissedVariationLeavesOtherGroupsUntouched() {
        resetSiblingsOnMiss = true
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67, 72], failed: [1, 3]))
        let fragments = scheduler.debugSnapshot.fragments
        let firstGroup = fragments.filter { $0.fromDegree == .i }
        let secondGroup = fragments.filter { $0.fromDegree != .i }
        XCTAssertEqual(firstGroup.count, 3)
        XCTAssertEqual(secondGroup.count, 3)

        scheduler.record(report(.fragment(fragmentId: firstGroup[0].id), notes: [60, 64]))
        scheduler.record(report(.fragment(fragmentId: secondGroup[0].id), notes: [67, 72], failed: [1]))

        let survivor = scheduler.debugSnapshot.fragments.first { $0.id == firstGroup[0].id }
        XCTAssertEqual(survivor?.consecutiveCorrect, 1, "a miss only resets variations sharing its anchor note")
    }

    // MARK: - Spaced-success ladder

    func testRescuePassClimbsLadderUntilMinPasses() {
        let scheduler = makeScheduler(minPasses: 2)
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67], failed: [0]))

        for seed in UInt64(200)...202 {
            passFresh(scheduler, seed: seed)
        }
        guard case .reask(_, _, let mistakeId) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected first rescue")
        }
        scheduler.record(report(.reask(mistakeId: mistakeId), seed: 100, notes: [60, 64, 67]))

        XCTAssertEqual(scheduler.queueSnapshot.count, 1, "one pass is not enough with minPasses=2")
        XCTAssertEqual(scheduler.queueSnapshot[0].currentClearance, 6, "gap widens after a pass")
        XCTAssertEqual(scheduler.queueSnapshot[0].questionsWaited, 0)

        for seed in UInt64(300)...305 {
            guard case .fresh = scheduler.nextQuestion(currentSettings: settings) else {
                return XCTFail("Second rescue should wait the widened 6-question gap")
            }
            passFresh(scheduler, seed: seed)
        }
        guard case .reask(_, _, let secondId) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected second rescue after 6 questions")
        }
        scheduler.record(report(.reask(mistakeId: secondId), seed: 100, notes: [60, 64, 67]))
        XCTAssertEqual(scheduler.pendingCount, 0, "second spaced pass clears the melody")
    }

    func testFailedRescueStepsLadderBackOneRung() {
        let scheduler = makeScheduler(minPasses: 3)
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67], failed: [0]))

        for seed in UInt64(200)...202 {
            passFresh(scheduler, seed: seed)
        }
        guard case .reask(_, _, let mistakeId) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected first rescue")
        }
        scheduler.record(report(.reask(mistakeId: mistakeId), seed: 100, notes: [60, 64, 67]))
        XCTAssertEqual(scheduler.queueSnapshot[0].currentClearance, 6)

        for seed in UInt64(300)...305 {
            passFresh(scheduler, seed: seed)
        }
        guard case .reask(_, _, let secondId) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected second rescue")
        }
        scheduler.record(report(.reask(mistakeId: secondId), seed: 100, notes: [60, 64, 67], failed: [1]))

        let after = scheduler.queueSnapshot[0]
        XCTAssertEqual(after.currentClearance, 3, "failure steps the ladder back one rung")
        XCTAssertEqual(after.totalFailures, 2)
        XCTAssertEqual(scheduler.debugSnapshot.gatedParentIds, [secondId], "failure re-gates with fragments")
    }

    // MARK: - Rescue failure re-gates and inflates like spaced mode

    func testFailedRescueRegatesAndInflatesRequirement() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64, 67], failed: [0]))
        let parent = scheduler.queueSnapshot[0]

        for seed in UInt64(200)...202 {
            passFresh(scheduler, seed: seed)
        }
        guard case .reask(_, _, let mistakeId) = scheduler.nextQuestion(currentSettings: settings) else {
            return XCTFail("Expected rescue")
        }

        scheduler.record(report(.reask(mistakeId: mistakeId), seed: 100, notes: [60, 64, 67], failed: [2]))

        let after = scheduler.queueSnapshot[0]
        XCTAssertEqual(after.questionsWaited, 0)
        XCTAssertEqual(after.totalFailures, 2)
        XCTAssertEqual(after.currentClearance, parent.currentClearance, "current steps back, floored at base")
        XCTAssertEqual(after.requiredClearance(clearance: 3, minPasses: 1), 6, "2 failures × clearance 3 inflate the requirement (minPasses 1)")
        XCTAssertEqual(scheduler.debugSnapshot.fragments.count, 3, "failed rescue re-gates with fresh fragment variations")
        XCTAssertEqual(scheduler.debugSnapshot.gatedParentIds, [mistakeId])
    }

    // MARK: - Dedupe across parents

    func testSharedIdentityFragmentsClearTogether() {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64], failed: [1]))
        scheduler.record(report(.fresh, seed: 101, notes: [60, 64, 67], failed: [1]))
        // Both melodies miss the same C4→E4, so each variation identity appears
        // once per parent: three variations × two parents.
        XCTAssertEqual(scheduler.debugSnapshot.fragments.count, 6)

        let asked = scheduler.debugSnapshot.fragments[0]
        let askedIdentity = asked.identity(octaveMatters: true)
        scheduler.record(report(.fragment(fragmentId: asked.id), notes: [60, 64]))

        for fragment in scheduler.debugSnapshot.fragments {
            if fragment.identity(octaveMatters: true) == askedIdentity {
                XCTAssertEqual(fragment.consecutiveCorrect, 1, "results apply to every row sharing the identity")
                XCTAssertEqual(fragment.questionsSinceAsked, 0, "shared identity is never asked twice in a row")
            } else {
                XCTAssertEqual(fragment.consecutiveCorrect, 0, "other variations are untouched")
            }
        }
    }

    // MARK: - Key changes

    func testQueuedFragmentTransposesToCurrentKey() {
        immediateDrills = true
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64], failed: [1]))

        let dMajor = PracticeSettingsSnapshot(key: Key(root: .d), melodySourceType: .random)
        // The C4→E4 miss expands to i→iii, i→iv, i→ii, all rendered in D major
        // from the fixed start D4. Order is shuffled, so drill all three.
        var served: Set<[UInt8]> = []
        for _ in 0..<3 {
            guard case .fragment(let drill) = scheduler.nextQuestion(currentSettings: dMajor) else {
                return XCTFail("Expected drill")
            }
            served.insert(drill.midiNotes)
            scheduler.record(report(.fragment(fragmentId: drill.fragmentId), notes: drill.midiNotes))
        }
        XCTAssertEqual(served, [[62, 66], [62, 67], [62, 64]], "i→iii/iv/ii in octave 4 render from D4 in D major")
    }

    // MARK: - Clear queue

    func testClearQueueEmptiesBothTables() throws {
        let scheduler = makeScheduler()
        scheduler.record(report(.fresh, seed: 100, notes: [60, 64], failed: [1]))
        scheduler.clearQueue()

        XCTAssertEqual(scheduler.pendingCount, 0)
        XCTAssertEqual(try mistakeRepo.loadAll().count, 0)
        XCTAssertEqual(try fragmentRepo.loadAll().count, 0)
    }
}
