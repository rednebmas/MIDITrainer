import CoreGraphics
import Foundation

/// Smooths gaze points: steady while the eyes rest on a spot, quick enough to follow when they jump. Each
/// point is first the median of the last five, so one wild frame (a blink) moves nothing, then goes through
/// the 1€ filter (Casiez, Roussel and Vogel, 2012): the faster the point moves, the less it is smoothed. On
/// Sam's iPad the camera's guesses moved 200 points a tenth of a second while he looked at one place, so the
/// speed counts for little: that jitter reads as speed.
nonisolated struct GazeFilter {
    private static let window = 5
    /// Hz while the point is still. Lower is steadier and slower.
    var steadyCutoff: Double
    /// How much the cutoff rises for each point per second the point moves.
    var speedGain: Double
    private let speedCutoff = 1.0
    private var last: (point: CGPoint, velocity: CGVector, time: Double)?
    private var recent: [CGPoint] = []

    init(steadyCutoff: Double = 0.3, speedGain: Double = 0.00003) {
        self.steadyCutoff = steadyCutoff
        self.speedGain = speedGain
    }

    mutating func filter(_ seen: CGPoint, at time: Double) -> CGPoint {
        recent = Array((recent + [seen]).suffix(Self.window))
        let point = Self.median(recent)
        guard let last, time > last.time else {
            last = (point, .zero, time)
            return point
        }
        let seconds = time - last.time
        let measured = CGVector(dx: (point.x - last.point.x) / seconds, dy: (point.y - last.point.y) / seconds)
        let velocity = Self.blend(last.velocity, measured, Self.weight(speedCutoff, seconds))
        let cutoff = steadyCutoff + speedGain * hypot(velocity.dx, velocity.dy)
        let smoothed = Self.blend(last.point, point, Self.weight(cutoff, seconds))
        self.last = (smoothed, velocity, time)
        return smoothed
    }

    mutating func reset() {
        last = nil
        recent = []
    }

    private static func median(_ points: [CGPoint]) -> CGPoint {
        let xs = points.map(\.x).sorted()
        let ys = points.map(\.y).sorted()
        return CGPoint(x: xs[xs.count / 2], y: ys[ys.count / 2])
    }

    private static func weight(_ cutoff: Double, _ seconds: Double) -> Double {
        let tau = 1 / (2 * .pi * cutoff)
        return 1 / (1 + tau / seconds)
    }

    private static func blend(_ from: CGPoint, _ to: CGPoint, _ weight: Double) -> CGPoint {
        CGPoint(x: from.x + weight * (to.x - from.x), y: from.y + weight * (to.y - from.y))
    }

    private static func blend(_ from: CGVector, _ to: CGVector, _ weight: Double) -> CGVector {
        CGVector(dx: from.dx + weight * (to.dx - from.dx), dy: from.dy + weight * (to.dy - from.dy))
    }
}
