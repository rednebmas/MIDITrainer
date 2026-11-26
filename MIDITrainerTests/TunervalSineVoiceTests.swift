import AVFoundation
import XCTest
@testable import MIDITrainer

/// Renders the sine offline and measures it, since pitch accuracy is the whole point of Tunerval.
final class TunervalSineVoiceTests: XCTestCase {
    private func render(pitch: Double, loudness: Double = 1, seconds: Double, renderSeconds: Double) throws -> [Float] {
        let format = try XCTUnwrap(SineVoice.format)
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        let voice = SineVoice()
        let node = voice.makeNode(format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        voice.play(pitch: pitch, loudness: loudness, seconds: seconds)

        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096))
        var samples: [Float] = []
        while samples.count < Int(renderSeconds * format.sampleRate) {
            XCTAssertEqual(try engine.renderOffline(4096, to: buffer), .success)
            samples += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        }
        return samples
    }

    /// Frequency from the first to the last rising zero crossing, interpolated between samples.
    private func frequency(_ samples: ArraySlice<Float>) -> Double {
        var crossings: [Double] = []
        for index in samples.indices.dropFirst() where samples[index - 1] < 0 && samples[index] >= 0 {
            let fraction = Double(-samples[index - 1] / (samples[index] - samples[index - 1]))
            crossings.append(Double(index - 1) + fraction)
        }
        guard let first = crossings.first, let last = crossings.last, crossings.count > 1 else { return 0 }
        return Double(crossings.count - 1) / ((last - first) / 44_100)
    }

    private func peak(_ samples: ArraySlice<Float>) -> Float {
        samples.map(abs).max() ?? 0
    }

    func testA4SoundsAt440HertzAndAFewCentsSharpIsMeasurable() throws {
        XCTAssertEqual(frequency(try render(pitch: 69, seconds: 1, renderSeconds: 1)[2_000..<40_000]), 440, accuracy: 0.05)
        let sharp = frequency(try render(pitch: 69.05, seconds: 1, renderSeconds: 1)[2_000..<40_000])
        XCTAssertEqual(1200 * log2(sharp / 440), 5, accuracy: 0.05, "5 cents sharp")
    }

    func testLoudnessScalesTheLevelAndTheToneEndsWithoutAClick() throws {
        let full = try render(pitch: 60, seconds: 0.3, renderSeconds: 0.5)
        let quiet = try render(pitch: 60, loudness: 0.6, seconds: 0.3, renderSeconds: 0.5)

        XCTAssertEqual(peak(quiet[2_000..<10_000]) / peak(full[2_000..<10_000]), 0.6, accuracy: 0.01)
        XCTAssertLessThan(peak(full[0..<20]), 0.01, "ramps in")
        XCTAssertEqual(peak(full[14_000..<20_000]), 0, "silent after its length plus the 10 ms ramp")
        let steps = zip(full.dropFirst(), full).map { abs($0 - $1) }
        XCTAssertLessThan(steps.max() ?? 1, 0.03, "no sample-to-sample jumps")
    }
}

@MainActor
final class TunervalVoiceClipTests: XCTestCase {
    func testEveryIntervalAndIncorrectHasABundledClipInTheSpeakersFormat() {
        let speaker = TunervalVoicePlayer()
        let phrases = TunervalSettings.intervalChoices.map(TunervalPhrase.interval) + [.incorrect]

        for phrase in phrases {
            XCTAssertGreaterThan(speaker.say(phrase), 0.2, phrase.resourceName)
        }
    }
}
