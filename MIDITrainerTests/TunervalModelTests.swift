import Combine
import XCTest
@testable import MIDITrainer

final class FakeTonePlayer: TunervalTonePlayer {
    var played: [TunervalTone] = []
    var silenced = 0

    func play(_ tone: TunervalTone) { played.append(tone) }
    func silence() { silenced += 1 }
}

final class FakeTunervalSpeaker: TunervalSpeaker {
    var said: [TunervalPhrase] = []

    func say(_ phrase: TunervalPhrase) -> TimeInterval {
        said.append(phrase)
        return 1
    }
}

@MainActor
final class TunervalModelTests: XCTestCase {
    private var sine: FakeTonePlayer!
    private var midi: FakeTonePlayer!
    private var speaker: FakeTunervalSpeaker!
    private var repository: TunervalAnswerRepository!
    private var settingsStore: SettingsStore!
    private var model: TunervalModel!
    private let outputName = CurrentValueSubject<String?, Never>(nil)

    override func setUp() async throws {
        sine = FakeTonePlayer()
        midi = FakeTonePlayer()
        speaker = FakeTunervalSpeaker()
        repository = TunervalAnswerRepository(db: try Database(path: NSTemporaryDirectory() + "tunerval_\(UUID().uuidString).sqlite"))
        settingsStore = SettingsStore(defaults: UserDefaults(suiteName: "TunervalModelTests-\(UUID().uuidString)")!)
        model = TunervalModel(
            settingsStore: settingsStore, sine: sine, midi: midi, speaker: speaker, repository: repository,
            outputName: outputName.eraseToAnyPublisher(), sleep: { _ in await Task.yield() }
        )
    }

    private func startAndWaitForPair(on player: FakeTonePlayer? = nil) async -> TunervalQuestion {
        let player = player ?? sine!
        let before = player.played.count
        if model.phase == .idle { model.start(seed: 11) }
        await waitFor { player.played.count == before + 2 }
        return model.question!
    }

    private func wrong(for question: TunervalQuestion) -> TunervalAnswer {
        TunervalAnswer.allCases.first { $0 != question.answer }!
    }

    func testAQuestionSpeaksItsIntervalThenPlaysTheReferenceThenTheQuestionNote() async {
        let question = await startAndWaitForPair()

        XCTAssertEqual(model.phase, .answering)
        XCTAssertEqual(speaker.said, [.interval(question.interval)])
        XCTAssertEqual(sine.played, [question.reference, question.question])
        XCTAssertTrue(midi.played.isEmpty)
    }

    func testACorrectAnswerIsSavedAndTheNextQuestionFollows() async throws {
        let question = await startAndWaitForPair()
        model.answer(question.answer)

        XCTAssertEqual(model.phase, .correct)
        XCTAssertEqual(try repository.entries().map(\.isCorrect), [true])
        XCTAssertEqual(model.scoreboard[question.interval].netCorrect, 1)
        XCTAssertEqual(model.answersToday, 1)
        _ = await startAndWaitForPair()
        XCTAssertEqual(model.phase, .answering)
    }

    func testAMissWaitsForNextAndEachCompareTapCountsAsAListen() async throws {
        let question = await startAndWaitForPair()
        model.answer(wrong(for: question))

        XCTAssertEqual(model.phase, .missed)
        XCTAssertEqual(model.givenAnswer, wrong(for: question))
        XCTAssertEqual(speaker.said.last, .incorrect)
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(sine.played.count, 2, "no new question until Next")

        model.answer(.sharp)
        await waitFor { self.sine.played.count == 4 }
        XCTAssertEqual(Array(sine.played.suffix(2)), [question.reference, question.tone(for: .sharp)])
        model.answer(.flat)
        await waitFor { self.sine.played.count == 6 }
        XCTAssertEqual(try repository.entries().count, 1, "compare taps aren't answers")

        model.next()
        await waitFor { self.sine.played.count == 8 }
        XCTAssertEqual(try repository.entries().map(\.listensAfterMiss), [2])
        XCTAssertEqual(model.phase, .answering)
    }

    func testReplayPlaysThePairAgainOnlyWhileAnswering() async {
        let question = await startAndWaitForPair()
        model.replay()
        await waitFor { self.sine.played.count == 4 }
        XCTAssertEqual(Array(sine.played.suffix(2)), [question.reference, question.question])

        model.answer(wrong(for: question))
        model.replay()
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(sine.played.count, 4)
    }

    func testStopSilencesBothPlayersAndKeepsTheListensSoFar() async throws {
        let question = await startAndWaitForPair()
        model.answer(wrong(for: question))
        model.answer(.inTune)
        await waitFor { self.sine.played.count == 4 }
        model.stop()

        XCTAssertEqual(model.phase, .idle)
        XCTAssertNil(model.question)
        XCTAssertEqual(sine.silenced, 1)
        XCTAssertEqual(midi.silenced, 1)
        XCTAssertEqual(try repository.entries().map(\.listensAfterMiss), [1])
    }

    func testMIDIOutIsUsedOnlyWhileAnOutputIsSelected() async throws {
        settingsStore.tunerval.sound = .midi
        _ = await startAndWaitForPair(on: sine)

        outputName.send("Nord Stage 3")
        XCTAssertTrue(model.usesMIDI)
        model.replay()
        await waitFor { self.midi.played.count == 2 }
        model.answer(model.question!.answer)
        XCTAssertEqual(try repository.entries().count, 1)

        outputName.send(nil)
        XCTAssertFalse(model.usesMIDI)
        XCTAssertEqual(midi.silenced, 1, "losing the output releases any MIDI note and bend")
    }

    func testSpeechCanBeTurnedOff() async {
        settingsStore.tunerval.speaksIntervals = false
        let question = await startAndWaitForPair()
        model.answer(wrong(for: question))

        XCTAssertTrue(speaker.said.isEmpty)
    }

    func testDifficultyAndGoalComeFromStoredHistory() async throws {
        settingsStore.tunerval.dailyGoal = 1
        let question = await startAndWaitForPair()
        model.answer(question.answer)
        XCTAssertEqual(model.goalDays, 1)
        model.stop()

        let reopened = TunervalModel(
            settingsStore: settingsStore, sine: sine, midi: midi, speaker: speaker, repository: repository,
            outputName: outputName.eraseToAnyPublisher(), sleep: { _ in await Task.yield() }
        )
        XCTAssertEqual(reopened.scoreboard[question.interval].netCorrect, 1)
        XCTAssertEqual(reopened.answersToday, 1)
        XCTAssertEqual(reopened.goalDays, 1)
    }
}
