import Combine
import XCTest
@testable import MIDITrainer

/// Keys played on another tab (such as Sing) must not answer or advance a Practice question.
final class PracticeInputGateTests: XCTestCase {
    private var cancellables: Set<AnyCancellable> = []

    func testHiddenPracticeIgnoresKeysUntilVisibleAgain() throws {
        let db = try Database(path: NSTemporaryDirectory() + "test_\(UUID().uuidString).sqlite")
        let settings = PracticeSettingsSnapshot(melodySourceType: .random)
        let midiService = MockMIDIService()
        let engine = PracticeEngine(
            midiService: midiService,
            sequenceGenerator: SequenceGenerator(),
            playbackScheduler: PlaybackScheduler(midiService: midiService),
            scoringService: ScoringService(),
            settingsRepository: SettingsSnapshotRepository(db: db),
            sessionRepository: SessionRepository(db: db),
            sequenceRepository: SequenceRepository(db: db),
            attemptRepository: AttemptRepository(db: db),
            replayHotkeyNotes: { [] },
            currentSettingsProvider: { settings }
        )
        let awaitingInput = expectation(description: "playback finished")
        var sequence: MelodySequence?
        var completed = false
        engine.$state.sink { state in
            if case .active(let played, false) = state, sequence == nil {
                sequence = played
                awaitingInput.fulfill()
            }
            if case .completed = state { completed = true }
        }.store(in: &cancellables)

        engine.playQuestion(settings: settings)
        wait(for: [awaitingInput], timeout: 15)
        let notes = try XCTUnwrap(sequence).notes.map(\.midiNoteNumber)

        engine.acceptsInput = false
        play(notes, on: midiService)
        XCTAssertFalse(completed, "keys played while Practice is hidden don't answer it")

        engine.acceptsInput = true
        play(notes, on: midiService)
        XCTAssertTrue(completed, "Practice answers normally once it's visible again")
    }

    private func play(_ notes: [UInt8], on midiService: MockMIDIService) {
        for note in notes {
            midiService.injectNoteEvent(.noteOn(noteNumber: note, velocity: 100))
            midiService.injectNoteEvent(.noteOff(noteNumber: note))
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    }
}
