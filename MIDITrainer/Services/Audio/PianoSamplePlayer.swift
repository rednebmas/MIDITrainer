import AVFoundation
import Foundation

/// Plays piano samples for given MIDI note numbers. One shared instance serves every feature.
final class PianoSamplePlayer {
    static let shared = PianoSamplePlayer()

    /// One strike of a note. It stops answering once its voice has been reused for a later note.
    struct Voice: Equatable {
        let index: Int
        let strike: Int
    }

    private static let poolSize = 16
    private static let releaseSteps = 8
    private static let releaseStep: TimeInterval = 0.02
    private static let releaseFactor: Float = 0.6

    private let engine: PianoAudioEngine
    private let library = PianoSampleLibrary()
    private let voices = (0..<poolSize).map { _ in PianoVoiceNodes() }
    private var strikes = Array(repeating: 0, count: poolSize)
    private var idle = Set(0..<poolSize)

    init() {
        engine = PianoAudioEngine(voices: voices)
    }

    /// Puts another source (Tunerval's sine and voice) on the shared engine, so the session stays single.
    func attach(_ node: AVAudioNode, format: AVAudioFormat) {
        engine.attach(node, format: format)
    }

    func switchSession(to mode: AudioSessionMode) throws {
        stopAll()
        try engine.switchSession(to: mode)
    }

    @discardableResult
    func play(midiNote: UInt8, velocity: UInt8 = 100) -> Voice? {
        ensureRunning()
        guard engine.isRunning, let sound = library.sound(for: midiNote) else { return nil }
        let voice = nextVoice()
        let nodes = voices[voice.index]
        nodes.player.stop()
        nodes.pitch.rate = sound.rate
        nodes.player.volume = Float(velocity) / 127.0
        nodes.player.scheduleBuffer(sound.buffer, at: nil, options: [])
        nodes.player.play()
        return voice
    }

    /// Damps a note the way lifting a key does. A voice already reused for another note is left alone.
    func release(_ voice: Voice) {
        fade(voice, stepsLeft: Self.releaseSteps)
    }

    private func fade(_ voice: Voice, stepsLeft: Int) {
        guard strikes[voice.index] == voice.strike else { return }
        let player = voices[voice.index].player
        guard stepsLeft > 0 else {
            idle.insert(voice.index)
            return player.stop()
        }
        player.volume *= Self.releaseFactor
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseStep) { [weak self] in
            self?.fade(voice, stepsLeft: stepsLeft - 1)
        }
    }

    /// A silent voice if there is one, otherwise the one struck longest ago.
    private func nextVoice() -> Voice {
        let candidates = idle.isEmpty ? Set(strikes.indices) : idle
        let index = candidates.min { strikes[$0] < strikes[$1] } ?? 0
        idle.remove(index)
        strikes[index] = (strikes.max() ?? 0) + 1
        return Voice(index: index, strike: strikes[index])
    }

    func stopAll() {
        voices.forEach { $0.player.stop() }
        idle = Set(strikes.indices)
    }

    var isRunning: Bool { engine.isRunning }

    func suspend() throws {
        stopAll()
        try engine.suspend()
    }

    func resume() {
        engine.resume()
    }

    func ensureRunning() {
        engine.ensureRunning()
    }

    #if DEBUG
    func observeOutputPeak(_ report: @escaping @Sendable (Float) -> Void) {
        engine.observeOutputPeak(report)
    }
    #endif
}
