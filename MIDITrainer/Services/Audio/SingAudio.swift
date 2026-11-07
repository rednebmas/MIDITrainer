import AVFoundation

/// Everything a Sing drill needs from the audio hardware.
protocol SingAudio: AnyObject {
    var outputIsHeadphones: Bool { get }
    func requestPermission() async -> Bool
    func begin(onFrames: @escaping @MainActor ([PitchFrame]) -> Void, onInterrupted: @escaping @MainActor () -> Void) throws
    func end()
    func playReference(midiNote: Int)
    func stopReference()
    /// Called as each reference starts, ahead of grading; only a simulated singer needs it.
    func prepareToListen(for target: Int)
}

extension SingAudio {
    func prepareToListen(for target: Int) {}
}

final class LiveSingAudio: SingAudio {
    private let piano: PianoSamplePlayer
    private let microphone = MicrophoneCapture()

    init(piano: PianoSamplePlayer = .shared) {
        self.piano = piano
    }

    var outputIsHeadphones: Bool { AudioSessionMode.outputIsHeadphones }

    func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func begin(onFrames: @escaping @MainActor ([PitchFrame]) -> Void, onInterrupted: @escaping @MainActor () -> Void) throws {
        try piano.switchSession(to: .singing)
        try microphone.start(onFrames: onFrames, onInterrupted: onInterrupted)
    }

    func end() {
        microphone.stop()
        try? piano.switchSession(to: .playback)
    }

    func playReference(midiNote: Int) {
        piano.play(midiNote: UInt8(clamping: midiNote))
    }

    func stopReference() {
        piano.stopAll()
    }
}
