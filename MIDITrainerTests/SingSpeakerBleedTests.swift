import AVFoundation
import XCTest
@testable import MIDITrainer

/// Why a harmony root stops before grading on the speaker: with the real piano samples in the
/// mic, the tracker drifts off the voice, and an octave "holds" with nobody singing.
/// `scripts/sing_check/bleed.sh` measures the same on Sam's recorded voice.
final class SingSpeakerBleedTests: XCTestCase {
    private let rate = 44_100.0

    private func pianoSample(_ midi: Int, seconds: Double) throws -> [Float] {
        let names = ["C", "Cs", "D", "Ds", "E", "F", "Fs", "G", "Gs", "A", "As", "B"]
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Piano.ff.\(names[midi % 12])\(midi / 12 - 1)", withExtension: "mp3"))
        let file = try AVAudioFile(forReading: url)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        XCTAssertEqual(file.processingFormat.sampleRate, rate)
        let channel = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        let restrike = Int(2 * rate)
        return (0..<Int(seconds * rate)).map { index in index % restrike < channel.count ? channel[index % restrike] : 0 }
    }

    private func voice(_ midi: Double, seconds: Double) -> [Float] {
        var phase = 0.0
        return (0..<Int(seconds * rate)).map { index in
            phase += 2 * .pi * PitchMath.hz(fromMidi: midi + 0.15 * sin(2 * .pi * 5 * Double(index) / rate)) / rate
            return Float((1...6).reduce(0.0) { $0 + sin(Double($1) * phase) / Double($1 * $1) } * 0.2)
        }
    }

    private func rms(_ samples: [Float]) -> Float {
        (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }

    private func shareTracking(_ midi: Double, in samples: [Float]) -> Double {
        let frames = PitchTracker(sampleRate: rate).append(samples).dropFirst(30)
        return Double(frames.filter { $0.midi.map { abs($0 - midi) <= 0.5 } ?? false }.count) / Double(frames.count)
    }

    func testAnEqualLevelRootPullsTheTrackerOffTheVoice() throws {
        let sung = voice(57, seconds: 3)
        let root = try pianoSample(52, seconds: 3)
        XCTAssertGreaterThan(shareTracking(57, in: sung), 0.95)
        let gain = rms(sung) / rms(root)
        let mixed = zip(sung, root).map { $0 + gain * $1 }
        XCTAssertLessThan(shareTracking(57, in: mixed), 0.9, "a perfect 4th above E3, root and voice at equal level")
    }

    func testAnOctaveRootAloneFakesAHold() throws {
        var recorder = SungNoteRecorder(targetMidi: 57, holdSeconds: 1)
        PitchTracker(sampleRate: rate).append(try pianoSample(45, seconds: 4)).forEach { recorder.append($0) }
        guard case .finished(.held) = recorder.status else { return XCTFail("expected the piano alone to pass an octave") }
        XCTAssertTrue(SingTrialPlan(outputIsHeadphones: false, drill: .harmony).stopsReference)
    }
}
