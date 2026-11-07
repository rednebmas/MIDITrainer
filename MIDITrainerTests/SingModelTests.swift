import XCTest
@testable import MIDITrainer

private final class FakeSingAudio: SingAudio {
    var permitted = true
    var outputIsHeadphones = false
    var events: [String] = []
    var onFrames: (@MainActor ([PitchFrame]) -> Void)?
    private var nextTime = 0.0

    func requestPermission() async -> Bool { permitted }

    func begin(onFrames: @escaping @MainActor ([PitchFrame]) -> Void, onInterrupted: @escaping @MainActor () -> Void) throws {
        events.append("begin")
        self.onFrames = onFrames
    }

    func end() { events.append("end") }
    func playReference(midiNote: Int) { events.append("play \(midiNote)") }
    func stopReference() { events.append("stop") }

    @MainActor func sing(midi: Double?, seconds: Double) {
        let frames = (0..<Int(seconds * 100)).map { index in
            PitchFrame(time: nextTime + Double(index) * 0.01, midi: midi)
        }
        nextTime += seconds
        onFrames?(frames)
    }
}

@MainActor
final class SingModelTests: XCTestCase {
    private var audio: FakeSingAudio!
    private var model: SingModel!
    private var repository: SingResultRepository!

    override func setUp() async throws {
        audio = FakeSingAudio()
        let defaults = UserDefaults(suiteName: "SingModelTests-\(UUID().uuidString)")!
        repository = SingResultRepository(db: try Database(path: NSTemporaryDirectory() + "sing_\(UUID().uuidString).sqlite"))
        model = SingModel(settingsStore: SettingsStore(defaults: defaults), audio: audio, repository: repository, sleep: { _ in await Task.yield() })
    }

    private func waitFor(_ condition: () -> Bool) async {
        for _ in 0..<1000 where !condition() { await Task.yield() }
        XCTAssertTrue(condition())
    }

    func testSpeakerNoteStopsThePianoBeforeGradingThenSavesAndMovesOn() async throws {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        let target = try XCTUnwrap(model.targetMidi)
        XCTAssertEqual(audio.events, ["begin", "play \(target)", "stop"], "the piano is silent before the mic is graded")

        audio.sing(midi: Double(target) + 12.1, seconds: 3.2)
        await waitFor { audio.events.filter { $0.hasPrefix("play") }.count == 2 }
        XCTAssertEqual(model.lastResult?.targetMidi, target)
        XCTAssertEqual(model.lastResult?.grade.centerCents ?? 0, 10, accuracy: 0.5)
        XCTAssertEqual(try repository.dailyProgress().first?.noteCount, 1)
        XCTAssertEqual(model.progress.first?.noteCount, 1)
        XCTAssertTrue((45...57).contains(model.targetMidi ?? 0))

        model.stop()
        XCTAssertEqual(audio.events.last, "end")
        XCTAssertEqual(model.phase, .idle)
        XCTAssertFalse(model.isRunning)
    }

    func testHeadphonesKeepTheReferenceSoundingWhileGrading() async {
        audio.outputIsHeadphones = true
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        XCTAssertEqual(audio.events.count, 2)
        XCTAssertFalse(audio.events.contains("stop"))
        model.stop()
    }

    func testDeniedMicrophoneShowsNoticeWithoutStartingAudio() async {
        audio.permitted = false
        model.start()
        await waitFor { model.notice == .microphoneDenied }
        XCTAssertEqual(audio.events, [])
        XCTAssertFalse(model.isRunning)
    }

    func testSilenceStopsTheDrillInsteadOfRepeatingForever() async {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        audio.sing(midi: nil, seconds: 6.1)
        await waitFor { model.notice == .noVoiceHeard }
        XCTAssertEqual(audio.events.last, "end")
        XCTAssertEqual(try repository.dailyProgress(), [])
    }

    func testFramesOutsideListeningAreIgnored() async {
        model.start(seed: 3)
        await waitFor { model.phase == .sing }
        model.stop()
        audio.sing(midi: 45, seconds: 1)
        XCTAssertTrue(model.trace.frames.isEmpty)
        XCTAssertNil(model.liveWobbleCents)
    }
}
