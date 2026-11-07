import AVFoundation
import Foundation

/// Plays piano samples for given MIDI note numbers. One shared engine serves every feature,
/// and it owns switching the audio session because the engine must stop across that switch.
final class PianoSamplePlayer {
    static let shared = PianoSamplePlayer()
    /// Notes with a real sample (E2 to C6); others play the nearest sample at the wrong pitch.
    static let sampledNotes = 40...84

    private let audioEngine = AVAudioEngine()
    private let mixer = AVAudioMixerNode()
    private var sampleBuffers: [UInt8: AVAudioPCMBuffer] = [:]
    private let playerPool: [AVAudioPlayerNode]
    private var voiceStartTimes: [Date?]
    private let poolSize = 16
    private var sessionMode = AudioSessionMode.playback
    private var observers: [NSObjectProtocol] = []

    private let noteNames = ["C", "Cs", "D", "Ds", "E", "F", "Fs", "G", "Gs", "A", "As", "B"]

    init() {
        var players: [AVAudioPlayerNode] = []
        for _ in 0..<poolSize {
            players.append(AVAudioPlayerNode())
        }
        self.playerPool = players
        self.voiceStartTimes = Array(repeating: nil, count: poolSize)

        setupAudioEngine()
        loadSamples()
        observeAudioChanges()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private func setupAudioEngine() {
        // Every sample is 44.1 kHz stereo; explicit formats avoid degenerate nil-format connections.
        let sampleFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        audioEngine.attach(mixer)
        audioEngine.connect(mixer, to: audioEngine.mainMixerNode, format: sampleFormat)
        for player in playerPool {
            audioEngine.attach(player)
            audioEngine.connect(player, to: mixer, format: sampleFormat)
        }

        do {
            try sessionMode.activate()
        } catch {
            print("Failed to configure audio session: \(error)")
        }
        startEngine()
    }

    /// Rewires to the current hardware format, which changes across session and route changes.
    private func startEngine() {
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

    func switchSession(to mode: AudioSessionMode) throws {
        stopAll()
        audioEngine.stop()
        sessionMode = mode
        defer { startEngine() }
        try mode.activate()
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

    private func loadSamples() {
        // Load samples for MIDI notes we have (approximately E2 to C6)
        // MIDI note 40 = E2, 84 = C6
        for midiNote: UInt8 in 36...96 {
            if let buffer = loadSample(for: midiNote) {
                sampleBuffers[midiNote] = buffer
            }
        }
        print("Loaded \(sampleBuffers.count) piano samples")
    }

    private func loadSample(for midiNote: UInt8) -> AVAudioPCMBuffer? {
        let octave = Int(midiNote) / 12 - 1
        let noteIndex = Int(midiNote) % 12
        let noteName = noteNames[noteIndex]
        let filename = "Piano.ff.\(noteName)\(octave)"

        guard let url = Bundle.main.url(forResource: filename, withExtension: "mp3") else {
            return nil
        }

        do {
            let audioFile = try AVAudioFile(forReading: url)
            let format = audioFile.processingFormat
            let frameCount = AVAudioFrameCount(audioFile.length)

            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
                return nil
            }

            try audioFile.read(into: buffer)
            return buffer
        } catch {
            print("Failed to load sample \(filename): \(error)")
            return nil
        }
    }

    /// Play a note by MIDI number
    func play(midiNote: UInt8, velocity: UInt8 = 100) {
        guard let buffer = sampleBuffers[midiNote] else {
            // Try to find nearest available sample
            if let nearestBuffer = findNearestSample(for: midiNote) {
                playBuffer(nearestBuffer, velocity: velocity)
            }
            return
        }
        playBuffer(buffer, velocity: velocity)
    }

    private func playBuffer(_ buffer: AVAudioPCMBuffer, velocity: UInt8) {
        ensureRunning()
        guard audioEngine.isRunning else { return }
        let voiceIndex = selectVoice()
        let player = playerPool[voiceIndex]

        if player.isPlaying {
            player.stop()
        }

        voiceStartTimes[voiceIndex] = Date()
        player.volume = Float(velocity) / 127.0
        player.scheduleBuffer(buffer, at: nil, options: [])
        player.play()
    }

    private func selectVoice() -> Int {
        for i in 0..<poolSize {
            if !playerPool[i].isPlaying {
                return i
            }
        }
        var oldestIndex = 0
        var oldestTime = Date.distantFuture
        for i in 0..<poolSize {
            if let startTime = voiceStartTimes[i], startTime < oldestTime {
                oldestTime = startTime
                oldestIndex = i
            }
        }
        return oldestIndex
    }

    private func findNearestSample(for midiNote: UInt8) -> AVAudioPCMBuffer? {
        // Search for nearest available sample (within an octave)
        for offset in 0...12 {
            if let buffer = sampleBuffers[midiNote + UInt8(offset)] {
                return buffer
            }
            if midiNote >= UInt8(offset), let buffer = sampleBuffers[midiNote - UInt8(offset)] {
                return buffer
            }
        }
        return nil
    }

    /// Stop all currently playing notes
    func stopAll() {
        for player in playerPool {
            player.stop()
        }
    }

    /// Ensure the audio engine is running
    func ensureRunning() {
        guard !audioEngine.isRunning else { return }
        try? sessionMode.activate()
        startEngine()
    }
}
