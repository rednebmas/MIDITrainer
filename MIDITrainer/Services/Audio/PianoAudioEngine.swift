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
    private var players: [AVAudioPlayerNode] = []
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

        AudioLog.shared.note("engine created: \(AppInfo.summary)")
        activateSession()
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
        if let player = node as? AVAudioPlayerNode { players.append(player) }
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
        AudioLog.shared.note("engine put to sleep in the background")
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
        activateSession()
        start()
    }

    private func activateSession() {
        do {
            try sessionMode.activate()
        } catch {
            AudioLog.shared.note("the audio session would not activate: \(error)")
        }
    }

    /// Rewires to the current hardware format, which changes across session and route changes. A player that
    /// was playing when the engine stopped goes on saying it is and plays nothing more, so each is stopped
    /// here and starts again with its next sound.
    private func start() {
        let hardware = audioEngine.outputNode.outputFormat(forBus: 0)
        if hardware.sampleRate > 0, hardware.channelCount > 0 {
            audioEngine.connect(audioEngine.mainMixerNode, to: audioEngine.outputNode, format: hardware)
        }
        players.forEach { $0.stop() }
        audioEngine.prepare()
        do {
            try audioEngine.start()
            AudioLog.shared.note("engine started: \(AudioSessionMode.state)")
        } catch {
            AudioLog.shared.note("engine would not start: \(error) \(AudioSessionMode.state)")
        }
    }

    private var saysOfItself: String { audioEngine.isRunning ? "says it is running" : "has stopped" }

    /// The engine stops itself when the output's format changes, a route change included.
    private func outputChanged() {
        AudioLog.shared.note("the output changed: the engine \(saysOfItself)")
        ensureRunning()
    }

    /// iOS took the output away, or gave it back. The engine is stopped here whatever it says of itself, so that
    /// it starts clean. While the interruption lasts it stays stopped: its end, or the next sound, starts it.
    private func interrupted(_ interruption: AudioInterruption) {
        AudioLog.shared.note("\(interruption.summary): the engine \(saysOfItself)")
        audioEngine.stop()
        if interruption.hasEnded { ensureRunning() }
    }

    private func observeAudioChanges() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: audioEngine, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.outputChanged() }
            },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] in
                let interruption = AudioInterruption($0)
                MainActor.assumeIsolated { self?.interrupted(interruption) }
            }
        ] + AudioSessionMode.loggedChanges.map { name, event in
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                AudioLog.shared.note("\(event): \(AudioSessionMode.state)")
            }
        }
    }
}
