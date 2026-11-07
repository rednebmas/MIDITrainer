import Foundation

nonisolated struct WobbleMeasurement: Equatable {
    let widthCents: Double
    let rateHz: Double
}

/// Measures pitch wobble the way `SongCoach/spike/vibrato_check.py` does. That method
/// passed synthetic and piano controls; a naive standard deviation reports false wobble.
nonisolated enum WobbleMeter {
    private static let step = PitchTracker.frameStep
    private static let splitSemitones = 0.8
    private static let minSeconds = 0.6
    private static let trimSeconds = 0.1
    private static let bandHz = 3.5...9.0
    private static let minTransformSize = 512
    private static let liveWindowSeconds = 1.0

    /// Voiced runs that stay near their own median, trimmed at both ends, at least 0.6 s long.
    static func heldStretches(_ midi: [Double?]) -> [[Double]] {
        let trim = Int((trimSeconds / step).rounded())
        var stretches: [[Double]] = []
        var current: [Double] = []
        for index in 0...midi.count {
            let value = index < midi.count ? midi[index] : nil
            let broke = !current.isEmpty && (value.map { abs($0 - PitchMath.median(current)) > splitSemitones } ?? true)
            if broke {
                let inner = current.count > 2 * trim ? Array(current[trim..<(current.count - trim)]) : []
                if Double(inner.count) * step >= minSeconds { stretches.append(inner) }
                current = []
            }
            if let value { current.append(value) }
        }
        return stretches
    }

    static func measure(_ stretch: [Double]) -> WobbleMeasurement {
        let cents = detrendedCents(stretch)
        let size = max(cents.count, minTransformSize)
        let bins = bandBins(size: size)
        let spectrum = bins.map { dft(cents, bin: $0, size: size) }
        let filtered = cents.indices.map { index in inverse(spectrum, bins: bins, index: index, size: size) }
        return WobbleMeasurement(
            widthCents: 2 * 2.0.squareRoot() * standardDeviation(filtered),
            rateHz: peakRate(cents, bins: bins, size: size)
        )
    }

    /// Width of the most recent held stretch in the trailing ~1 s, for the live meter.
    static func liveWidth(_ frames: [PitchFrame]) -> Double? {
        guard let latest = frames.last?.time else { return nil }
        let recent = frames.drop { $0.time < latest - liveWindowSeconds }.map(\.midi)
        return heldStretches(recent).last.map { measure($0).widthCents }
    }

    private static func detrendedCents(_ values: [Double]) -> [Double] {
        let fit = quadraticFit(values)
        return values.indices.map { (values[$0] - fit($0)) * 100 }
    }

    private static func quadraticFit(_ values: [Double]) -> (Int) -> Double {
        let scale = max(Double(values.count - 1) / 2, 1)
        let position = { (index: Int) in (Double(index) - scale) / scale }
        var moments = [Double](repeating: 0, count: 5)
        var targets = [Double](repeating: 0, count: 3)
        for (index, value) in values.enumerated() {
            let x = position(index)
            var power = 1.0
            for order in 0..<5 {
                moments[order] += power
                if order < 3 { targets[order] += power * value }
                power *= x
            }
        }
        let c = solve3x3(moments, targets)
        return { index in
            let x = position(index)
            return c[0] + c[1] * x + c[2] * x * x
        }
    }

    private static func solve3x3(_ m: [Double], _ t: [Double]) -> [Double] {
        var matrix = [[m[0], m[1], m[2], t[0]], [m[1], m[2], m[3], t[1]], [m[2], m[3], m[4], t[2]]]
        for pivot in 0..<3 {
            let best = (pivot..<3).max { abs(matrix[$0][pivot]) < abs(matrix[$1][pivot]) } ?? pivot
            matrix.swapAt(pivot, best)
            guard matrix[pivot][pivot] != 0 else { return [t[0] / max(m[0], 1), 0, 0] }
            for row in 0..<3 where row != pivot {
                let factor = matrix[row][pivot] / matrix[pivot][pivot]
                for column in pivot..<4 { matrix[row][column] -= factor * matrix[pivot][column] }
            }
        }
        return (0..<3).map { matrix[$0][3] / matrix[$0][$0] }
    }

    private static func bandBins(size: Int) -> [Int] {
        (1..<(size / 2)).filter { bandHz.contains(Double($0) / (Double(size) * step)) }
    }

    private static func dft(_ values: [Double], bin: Int, size: Int) -> (re: Double, im: Double) {
        let omega = 2 * Double.pi * Double(bin) / Double(size)
        var re = 0.0
        var im = 0.0
        for (index, value) in values.enumerated() {
            re += value * cos(omega * Double(index))
            im -= value * sin(omega * Double(index))
        }
        return (re, im)
    }

    private static func inverse(_ spectrum: [(re: Double, im: Double)], bins: [Int], index: Int, size: Int) -> Double {
        var sum = 0.0
        for (bin, value) in zip(bins, spectrum) {
            let angle = 2 * Double.pi * Double(bin) * Double(index) / Double(size)
            sum += value.re * cos(angle) - value.im * sin(angle)
        }
        return 2 * sum / Double(size)
    }

    private static func peakRate(_ cents: [Double], bins: [Int], size: Int) -> Double {
        let denominator = Double(max(cents.count - 1, 1))
        let windowed = cents.enumerated().map { $1 * (0.5 - 0.5 * cos(2 * Double.pi * Double($0) / denominator)) }
        let peak = bins.max { power(windowed, bin: $0, size: size) < power(windowed, bin: $1, size: size) }
        return Double(peak ?? 0) / (Double(size) * step)
    }

    private static func power(_ values: [Double], bin: Int, size: Int) -> Double {
        let value = dft(values, bin: bin, size: size)
        return value.re * value.re + value.im * value.im
    }

    private static func standardDeviation(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let mean = values.reduce(0, +) / Double(values.count)
        return (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)).squareRoot()
    }
}
