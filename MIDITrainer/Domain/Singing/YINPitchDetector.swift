import Accelerate
import Foundation

/// YIN fundamental-frequency estimator with parabolic interpolation, so readings
/// resolve far finer than one sample period. Stateless apart from a reused scratch buffer.
nonisolated final class YINPitchDetector {
    static let minHz = 60.0
    static let maxHz = 1100.0
    private static let windowSeconds = 0.02
    private static let dipThreshold = 0.15
    private static let voicedLimit = 0.3
    private static let silenceRMS = 0.002

    let sampleRate: Double
    let requiredSamples: Int
    private let windowLength: Int
    private let minPeriod: Int
    private let maxPeriod: Int
    private var normalized: [Double]

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        windowLength = Int(sampleRate * Self.windowSeconds)
        minPeriod = max(2, Int(sampleRate / Self.maxHz))
        maxPeriod = Int(sampleRate / Self.minHz)
        requiredSamples = windowLength + maxPeriod + 2
        normalized = Array(repeating: 1, count: maxPeriod + 2)
    }

    /// Reads the first `requiredSamples` of `samples`; returns Hz, or nil when unvoiced.
    func detect(_ samples: UnsafeBufferPointer<Float>) -> Double? {
        guard samples.count >= requiredSamples, rootMeanSquare(samples) >= Self.silenceRMS else { return nil }
        fillNormalizedDifference(samples)
        guard let period = bestPeriod() else { return nil }
        return sampleRate / interpolated(period)
    }

    private func rootMeanSquare(_ samples: UnsafeBufferPointer<Float>) -> Double {
        guard let base = samples.baseAddress else { return 0 }
        var meanSquare: Float = 0
        vDSP_measqv(base, 1, &meanSquare, vDSP_Length(windowLength))
        return Double(meanSquare).squareRoot()
    }

    private func fillNormalizedDifference(_ samples: UnsafeBufferPointer<Float>) {
        guard let base = samples.baseAddress else { return }
        var runningSum = 0.0
        var difference: Float = 0
        normalized[0] = 1
        for period in 1...(maxPeriod + 1) {
            vDSP_distancesq(base, 1, base + period, 1, &difference, vDSP_Length(windowLength))
            runningSum += Double(difference)
            normalized[period] = runningSum > 0 ? Double(difference) * Double(period) / runningSum : 1
        }
    }

    private func bestPeriod() -> Int? {
        var lowest = minPeriod
        var period = minPeriod
        while period <= maxPeriod {
            if normalized[period] < Self.dipThreshold {
                while period < maxPeriod, normalized[period + 1] < normalized[period] { period += 1 }
                return period
            }
            if normalized[period] < normalized[lowest] { lowest = period }
            period += 1
        }
        return normalized[lowest] < Self.voicedLimit ? lowest : nil
    }

    private func interpolated(_ period: Int) -> Double {
        let before = normalized[period - 1]
        let at = normalized[period]
        let after = normalized[period + 1]
        let curvature = before - 2 * at + after
        guard curvature > 0 else { return Double(period) }
        return Double(period) + 0.5 * (before - after) / curvature
    }
}
