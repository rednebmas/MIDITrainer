import AVFoundation
import XCTest
@testable import MIDITrainer

/// The click through the real audio engine. An interruption is posted the way iOS posts one; the engine stops
/// itself when it is told of one, so these run without iOS taking the output away.
@MainActor
final class SpeakerClickSinkTests: XCTestCase {
    private let file = FileManager.default.temporaryDirectory.appending(path: "click-\(UUID().uuidString)/audio-log.txt")
    private lazy var log = AudioLog(file: file)
    private var piano: PianoSamplePlayer!
    private var sink: SpeakerClickSink!

    override func setUp() async throws {
        piano = PianoSamplePlayer()
        try XCTSkipUnless(piano.isRunning, "no audio output here")
        sink = SpeakerClickSink(piano: piano, log: log)
    }

    override func tearDown() async throws {
        interrupt(.ended)
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    func testAClickRunComesBackByItselfWhenAnInterruptionEnds() async throws {
        sink.wake()
        try await click(3)
        XCTAssertTrue(log.text().contains("the first click reached the speaker"))

        interrupt(.began)
        XCTAssertFalse(piano.isRunning)
        try await click(2)
        XCTAssertTrue(log.text().contains("click dropped: the engine is not running"))

        interrupt(.ended)
        try await click(3)
        sink.silence()
        XCTAssertTrue(log.text().contains("click run ended: 6 scheduled, 6 reached the speaker, 2 dropped"), log.text())
    }

    func testStartingAClickStartsAnEngineThatAnInterruptionLeftStopped() async throws {
        interrupt(.began)
        XCTAssertFalse(piano.isRunning)

        sink.wake()
        try await click(3)
        sink.silence()
        XCTAssertTrue(log.text().contains("click run ended: 3 scheduled, 3 reached the speaker, 0 dropped"), log.text())
    }

    func testAnInterruptionSaysWhetherItHasEnded() {
        let key = AVAudioSessionInterruptionTypeKey
        let began = Notification(name: AVAudioSession.interruptionNotification, userInfo: [key: AVAudioSession.InterruptionType.began.rawValue])
        let ended = Notification(name: AVAudioSession.interruptionNotification, userInfo: [
            key: AVAudioSession.InterruptionType.ended.rawValue,
            AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue
        ])
        XCTAssertFalse(AudioInterruption(began).hasEnded)
        XCTAssertTrue(AudioInterruption(ended).hasEnded)
        XCTAssertTrue(AudioInterruption(ended).shouldResume)
    }

    private func interrupt(_ type: AVAudioSession.InterruptionType) {
        NotificationCenter.default.post(
            name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue]
        )
    }

    /// Hands over clicks a tenth of a second apart, as the metronome does ahead of their time, and waits them out.
    private func click(_ count: Int) async throws {
        let first = HostClock.now() + 0.3
        for index in 0..<count {
            sink.play(MetronomeClick(time: first + Double(index) * 0.1, kind: .beat, level: 1))
        }
        try await Task.sleep(for: .seconds(0.4 + Double(count) * 0.1))
    }
}
