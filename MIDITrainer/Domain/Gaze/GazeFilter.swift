import CoreGraphics
import Foundation

/// Smooths gaze points: steady while the eyes rest on a spot, quick to follow when they jump. This is the
/// 1€ filter (Casiez, Roussel and Vogel, 2012): the faster the point moves, the less it is smoothed.
nonisolated struct GazeFilter {
    /// Hz while the point is still. Lower is steadier and slower.
    var steadyCutoff: Double
    /// How much the cutoff rises for each point per second the point moves.
    var speedGain: Double
    private let speedCutoff = 1.0
    private var last: (point: CGPoint, velocity: CGVector, time: Double)?

    init(steadyCutoff: Double = 0.6, speedGain: Double = 0.002) {
        self.steadyCutoff = steadyCutoff
        self.speedGain = speedGain
    }

    mutating func filter(_ point: CGPoint, at time: Double) -> CGPoint {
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
