import AVFoundation
import Foundation

/// One piano voice: a sample player, and the unit that retunes its sample to notes that have no recording.
struct PianoVoiceNodes {
    let player = AVAudioPlayerNode()
    let pitch = AVAudioUnitVarispeed()
}

/// The shared piano's engine. It owns switching the audio session, because the engine must stop
/// across that switch, and it restarts itself after route changes and interruptions.
final class PianoAudioEngine {
    private let audioEngine = AVAudioEngine()
    private let mixer = AVAudioMixerNode()
    private var sessionMode = AudioSessionMode.playback
    private var isSuspended = false
    private var observers: [NSObjectProtocol] = []

    init(voices: [PianoVoiceNodes]) {
        // Every sample is 44.1 kHz stereo; explicit formats avoid degenerate nil-format connections.
        let sampleFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        audioEngine.attach(mixer)
        audioEngine.connect(mixer, to: audioEngine.mainMixerNode, format: sampleFormat)
        for voice in voices {
            audioEngine.attach(voice.player)
            audioEngine.attach(voice.pitch)
            audioEngine.connect(voice.player, to: voice.pitch, format: sampleFormat)
            audioEngine.connect(voice.pitch, to: mixer, format: sampleFormat)
        }

        do {
            try sessionMode.activate()
        } catch {
            print("Failed to configure audio session: \(error)")
        }
        start()
        observeAudioChanges()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    var isRunning: Bool { audioEngine.isRunning }

    /// Adds another sound source beside the piano voices; connecting into a mixer works while running.
    func attach(_ node: AVAudioNode, format: AVAudioFormat) {
        audioEngine.attach(node)
        audioEngine.connect(node, to: mixer, format: format)
    }

    func switchSession(to mode: AudioSessionMode) throws {
        audioEngine.stop()
        sessionMode = mode
        defer { start() }
        try mode.activate()
    }

    func suspend() throws {
        isSuspended = true
        audioEngine.stop()
        try AudioSessionMode.deactivate()
    }

    func resume() {
        isSuspended = false
        ensureRunning()
    }

    #if DEBUG
    /// Reports the loudest sample of each buffer the piano sends to the output, for `CaptureDemo` and tests.
    func observeOutputPeak(_ report: @escaping @Sendable (Float) -> Void) {
        mixer.removeTap(onBus: 0)
        mixer.installTap(onBus: 0, bufferSize: 2048, format: mixer.outputFormat(forBus: 0)) { buffer, _ in
            guard let samples = buffer.floatChannelData?[0] else { return }
            report(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)).reduce(0) { max($0, abs($1)) })
        }
    }
    #endif

    func ensureRunning() {
        guard !isSuspended, !audioEngine.isRunning else { return }
        try? sessionMode.activate()
        start()
    }

    /// Rewires to the current hardware format, which changes across session and route changes.
    private func start() {
        let hardware = audioEngine.outputNode.outputFormat(forBus: 0)
        if hardware.sampleRate > 0, hardware.channelCount > 0 {
            audioEngine.connect(audioEngine.mainMixerNode, to: audioEngine.outputNode, format: hardware)
        }
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            print("Failed to start audio engine: \(error)")
        }
    }

    private func observeAudioChanges() {
        let center = NotificationCenter.default
        let restart: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.ensureRunning() }
        }
        observers = [
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: audioEngine, queue: .main, using: restart),
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main, using: restart)
        ]
    }
}
