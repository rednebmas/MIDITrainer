import Combine
import XCTest
@testable import MIDITrainer

/// Drives the real PracticeEngine and SchedulingCoordinator with the Learning source: the
/// deck's first excerpt is played, answered on the (mock) keyboard, stored and scheduled.
final class LearningPracticeIntegrationTests: XCTestCase {
    private var cancellables: Set<AnyCancellable> = []

    func testExcerptPlaysIsAnsweredAndMovesThePhraseOn() throws {
        let db = LearningFixture.database()
        let library = LearningLibrary(deck: LearningFixture.sample)
        let progressRepo = LearningProgressRepository(db: db)
        let settings = PracticeSettingsSnapshot(bpm: 240, melodySourceType: .learning, melodyLengthMin: 3, melodyLengthMax: 3)
        let coordinator = SchedulingCoordinator(
            initialMode: .adaptive,
            repository: MistakeQueueRepository(db: db),
            fragmentRepository: FragmentQueueRepository(db: db),
            statsRepository: StatsRepository(db: db),
            learningScheduler: LearningScheduler(repository: progressRepo, library: { library }),
            melodySource: { .learning },
            onModeChange: { _ in }
        )
        let midiService = MockMIDIService()
        let engine = PracticeEngine(
            midiService: midiService,
            sequenceGenerator: SequenceGenerator(learningLibrary: { library }),
            playbackScheduler: PlaybackScheduler(midiService: midiService),
            scoringService: ScoringService(),
            settingsRepository: SettingsSnapshotRepository(db: db),
            sessionRepository: SessionRepository(db: db),
            sequenceRepository: SequenceRepository(db: db),
            attemptRepository: AttemptRepository(db: db),
            replayHotkeyNotes: { [] },
            currentSettingsProvider: { settings },
            schedulingCoordinator: coordinator
        )
        let awaitingInput = expectation(description: "excerpt playback finished")
        let completed = expectation(description: "excerpt completed")
        var played: MelodySequence?
        engine.$state
            .receive(on: DispatchQueue.main)
            .sink { state in
                switch state {
                case .active(let sequence, false) where played == nil:
                    played = sequence
                    awaitingInput.fulfill()
                case .completed:
                    completed.fulfill()
                default:
                    break
                }
            }
            .store(in: &cancellables)
        completed.assertForOverFulfill = false

        engine.playQuestion(settings: settings)
        wait(for: [awaitingInput], timeout: 10)

        let sequence = try XCTUnwrap(played)
        XCTAssertEqual(sequence.notes.map(\.midiNoteNumber), [60, 60, 67], "Twinkle's first three notes in C")
        XCTAssertEqual(sequence.notes.map(\.durationBeats), [1, 1, 1])
        XCTAssertEqual(sequence.sourceName, "Twinkle Twinkle Little Star, phrase 1, notes 1-3 of 14")

        for note in sequence.notes.map(\.midiNoteNumber) {
            midiService.injectNoteEvent(.noteOn(noteNumber: note, velocity: 100))
            midiService.injectNoteEvent(.noteOff(noteNumber: note))
        }
        wait(for: [completed], timeout: 10)

        let progress = try XCTUnwrap(progressRepo.loadAll().first)
        XCTAssertEqual(progress.phraseId, "twinkle-01")
        XCTAssertEqual(progress.chainEnd, 3, "passing the first excerpt moves the phrase on")
        XCTAssertEqual(progress.gap, 0)
        XCTAssertEqual(try MistakeQueueRepository(db: db).loadAll().count, 0)
        let stored = try db.readWrite { try SQLStatement("SELECT sourceId, sourceName FROM melody_sequence ORDER BY id;", $0).rows() }
        XCTAssertEqual(stored.first, [.text("learning:twinkle-01:0:3"), .text("Twinkle Twinkle Little Star, phrase 1, notes 1-3 of 14")])
    }
}
