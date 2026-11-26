import AVFoundation
import Foundation

/// Plays piano samples for given MIDI note numbers. One shared instance serves every feature.
final class PianoSamplePlayer {
    static let shared = PianoSamplePlayer()

    private let engine: PianoAudioEngine
    private var sampleBuffers: [UInt8: AVAudioPCMBuffer] = [:]
    private let playerPool: [AVAudioPlayerNode]
    private var voiceStartTimes: [Date?]
    private let poolSize = 16

    private let noteNames = ["C", "Cs", "D", "Ds", "E", "F", "Fs", "G", "Gs", "A", "As", "B"]

    init() {
        var players: [AVAudioPlayerNode] = []
        for _ in 0..<poolSize {
            players.append(AVAudioPlayerNode())
        }
        self.playerPool = players
        self.voiceStartTimes = Array(repeating: nil, count: poolSize)

        engine = PianoAudioEngine(players: players)
        loadSamples()
    }

    /// Puts another source (Tunerval's sine and voice) on the shared engine, so the session stays single.
    func attach(_ node: AVAudioNode, format: AVAudioFormat) {
        engine.attach(node, format: format)
    }

    func switchSession(to mode: AudioSessionMode) throws {
        stopAll()
        try engine.switchSession(to: mode)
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
        guard engine.isRunning else { return }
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
        engine.ensureRunning()
    }
}
