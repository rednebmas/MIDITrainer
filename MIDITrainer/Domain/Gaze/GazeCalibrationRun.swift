import CoreGraphics
import Foundation

/// Five dots, one after another, that he looks at while the camera's guesses are gathered: the middle, then
/// each corner. The first part of each dot is left out, while his eyes travel to it.
nonisolated struct GazeCalibrationRun {
    struct Step: Equatable {
        let index: Int
        let target: CGPoint
        /// How far through this dot, from 0 to 1.
        let progress: Double
        let isGathering: Bool
    }

    static let dotSeconds = 1.8
    static let settleSeconds = 0.7
    private static let places: [CGPoint] = [
        CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.12, y: 0.12), CGPoint(x: 0.88, y: 0.12),
        CGPoint(x: 0.88, y: 0.88), CGPoint(x: 0.12, y: 0.88),
    ]

    let targets: [CGPoint]
    private var seen: [[CGPoint]]

    init(screen: CGSize) {
        targets = Self.places.map { CGPoint(x: $0.x * screen.width, y: $0.y * screen.height) }
        seen = Array(repeating: [], count: targets.count)
    }

    /// The dot showing `elapsed` seconds in. Nil once every dot has been shown.
    func step(at elapsed: Double) -> Step? {
        let index = Int(elapsed / Self.dotSeconds)
        guard elapsed >= 0, index < targets.count else { return nil }
        let into = elapsed - Double(index) * Self.dotSeconds
        return Step(index: index, target: targets[index], progress: into / Self.dotSeconds, isGathering: into >= Self.settleSeconds)
    }

    mutating func gather(_ point: CGPoint, at elapsed: Double) {
        guard let step = step(at: elapsed), step.isGathering else { return }
        seen[step.index].append(point)
    }

    /// Each dot with the middle of what was seen while he looked at it, which a blink or a glance away does not move.
    var pairs: [GazeCalibration.Pair] {
        zip(targets, seen).compactMap { target, points in
            Self.median(points).map { GazeCalibration.Pair(seen: $0, target: target) }
        }
    }

    private static func median(_ points: [CGPoint]) -> CGPoint? {
        guard !points.isEmpty else { return nil }
        let xs = points.map(\.x).sorted()
        let ys = points.map(\.y).sorted()
        return CGPoint(x: xs[xs.count / 2], y: ys[ys.count / 2])
    }
}
