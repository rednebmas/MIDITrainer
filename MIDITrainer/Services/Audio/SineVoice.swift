import AVFoundation
import os

/// A sine oscillator for the shared engine. Every level change ramps over 10 ms, so tones never click.
nonisolated final class SineVoice: Sendable {
    private struct State {
        var frequency = 440.0
        var loudness = 0.0
        var framesLeft = 0
        var level = 0.0
        var phase = 0.0
    }

    private static let sampleRate = 44_100.0
    private static let headroom = 0.35
    private static let rampStep = 1 / (0.01 * sampleRate)
    static let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)

    private let state = OSAllocatedUnfairLock(initialState: State())

    func makeNode(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [state] isSilence, _, frameCount, bufferList in
            guard let samples = UnsafeMutableAudioBufferListPointer(bufferList).first?.mData?
                .assumingMemoryBound(to: Float.self) else { return noErr }
            let silent = state.withLock { Self.render(into: samples, frames: Int(frameCount), state: &$0) }
            isSilence.pointee = ObjCBool(silent)
            return noErr
        }
    }

    func play(pitch: Double, loudness: Double, seconds: Double) {
        state.withLock {
            $0.frequency = 440 * pow(2, (pitch - 69) / 12)
            $0.loudness = loudness
            $0.framesLeft = Int(seconds * Self.sampleRate)
        }
    }

    func stop() {
        state.withLock { $0.framesLeft = 0 }
    }

    /// Returns true only when the whole buffer is silence, so the mixer never drops a tone's ramp-out.
    private static func render(into samples: UnsafeMutablePointer<Float>, frames: Int, state: inout State) -> Bool {
        let wasSilent = state.level == 0 && state.framesLeft == 0
        let increment = 2 * Double.pi * state.frequency / sampleRate
        for frame in 0..<frames {
            let target = state.framesLeft > 0 ? state.loudness : 0
            state.level += min(max(target - state.level, -rampStep), rampStep)
            samples[frame] = Float(sin(state.phase) * state.level * headroom)
            state.phase = (state.phase + increment).truncatingRemainder(dividingBy: 2 * .pi)
            state.framesLeft = max(state.framesLeft - 1, 0)
        }
        return wasSilent
    }
}

final class SineTonePlayer: TunervalTonePlayer {
    private let voice = SineVoice()
    private let piano: PianoSamplePlayer

    init(piano: PianoSamplePlayer = .shared) {
        self.piano = piano
        if let format = SineVoice.format {
            piano.attach(voice.makeNode(format: format), format: format)
        }
    }

    func play(_ tone: TunervalTone) {
        piano.ensureRunning()
        voice.play(pitch: tone.pitch, loudness: tone.loudness, seconds: tone.seconds)
    }

    func silence() {
        voice.stop()
    }
}
