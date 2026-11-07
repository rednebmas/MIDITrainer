import Combine
import XCTest
@testable import MIDITrainer

final class FakeSingAudio: SingAudio {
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
class SingModelTestCase: XCTestCase {
    var audio: FakeSingAudio!
    var model: SingModel!
    var repository: SingResultRepository!
    let keys = PassthroughSubject<KeyboardEvent, Never>()

    override func setUp() async throws {
        audio = FakeSingAudio()
        let defaults = UserDefaults(suiteName: "SingModelTests-\(UUID().uuidString)")!
        repository = SingResultRepository(db: try Database(path: NSTemporaryDirectory() + "sing_\(UUID().uuidString).sqlite"))
        model = SingModel(
            settingsStore: SettingsStore(defaults: defaults), audio: audio, repository: repository,
            keyboardEvents: keys.eraseToAnyPublisher(), sleep: { _ in await Task.yield() }
        )
    }
}

@MainActor
func waitFor(_ condition: () -> Bool) async {
    var met = condition()
    var attempts = 0
    while !met, attempts < 1000 {
        attempts += 1
        await Task.yield()
        met = condition()
    }
    XCTAssertTrue(met)
}
