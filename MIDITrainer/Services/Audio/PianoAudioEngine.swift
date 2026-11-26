import AVFoundation
import Foundation

/// The shared piano's engine. It owns switching the audio session, because the engine must stop
/// across that switch, and it restarts itself after route changes and interruptions.
final class PianoAudioEngine {
    private let audioEngine = AVAudioEngine()
    private let mixer = AVAudioMixerNode()
    private var sessionMode = AudioSessionMode.playback
    private var observers: [NSObjectProtocol] = []

    init(players: [AVAudioPlayerNode]) {
        // Every sample is 44.1 kHz stereo; explicit formats avoid degenerate nil-format connections.
        let sampleFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        audioEngine.attach(mixer)
        audioEngine.connect(mixer, to: audioEngine.mainMixerNode, format: sampleFormat)
        for player in players {
            audioEngine.attach(player)
            audioEngine.connect(player, to: mixer, format: sampleFormat)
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

    func ensureRunning() {
        guard !audioEngine.isRunning else { return }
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
