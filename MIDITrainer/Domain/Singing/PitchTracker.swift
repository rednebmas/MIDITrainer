import Foundation

/// Streams audio into `PitchFrame`s on a fixed 10 ms grid. Decimates to about 16 kHz
/// first, which keeps YIN cheap without hurting vocal-range resolution.
nonisolated final class PitchTracker {
    static let frameStep = 0.01
    private static let analysisRate = 16_000.0

    private let detector: YINPitchDetector
    private let decimation: Int
    private let hop: Double
    private var decimated: [Float] = []
    private var carrySum: Float = 0
    private var carryCount = 0
    private var position = 0.0
    private var nextTime: TimeInterval

    init(sampleRate: Double, startTime: TimeInterval = 0) {
        decimation = max(1, Int(sampleRate / Self.analysisRate))
        let rate = sampleRate / Double(decimation)
        detector = YINPitchDetector(sampleRate: rate)
        hop = rate * Self.frameStep
        nextTime = startTime
    }

    func append(_ samples: UnsafeBufferPointer<Float>) -> [PitchFrame] {
        decimate(samples)
        var frames: [PitchFrame] = []
        decimated.withUnsafeBufferPointer { buffer in
            while Int(position) + detector.requiredSamples <= buffer.count {
                let window = UnsafeBufferPointer(rebasing: buffer[Int(position)...])
                let midi = detector.detect(window).map(PitchMath.midi(fromHz:))
                frames.append(PitchFrame(time: nextTime, midi: midi))
                nextTime += Self.frameStep
                position += hop
            }
        }
        dropConsumedSamples()
        return frames
    }

    func append(_ samples: [Float]) -> [PitchFrame] {
        samples.withUnsafeBufferPointer { append($0) }
    }

    private func decimate(_ samples: UnsafeBufferPointer<Float>) {
        for sample in samples {
            carrySum += sample
            carryCount += 1
            if carryCount == decimation {
                decimated.append(carrySum / Float(decimation))
                carrySum = 0
                carryCount = 0
            }
        }
    }

    private func dropConsumedSamples() {
        let consumed = min(Int(position), decimated.count)
        decimated.removeFirst(consumed)
        position -= Double(consumed)
    }
}
