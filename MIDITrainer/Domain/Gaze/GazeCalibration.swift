import CoreGraphics
import Foundation

/// Corrects where the camera guesses he is looking, fitted from dots he looked at. An affine map, so it
/// takes up a guess that is shifted, stretched, turned or mirrored.
nonisolated struct GazeCalibration: Codable, Equatable {
    struct Pair {
        let seen: CGPoint
        let target: CGPoint
    }

    /// x' = xx·x + xy·y + x0 and y' = yx·x + yy·y + y0.
    let xx, xy, x0, yx, yy, y0: Double

    static let identity = GazeCalibration(xx: 1, xy: 0, x0: 0, yx: 0, yy: 1, y0: 0)

    func apply(_ point: CGPoint) -> CGPoint {
        CGPoint(x: xx * point.x + xy * point.y + x0, y: yx * point.x + yy * point.y + y0)
    }

    /// The map that brings what was seen nearest the targets, by least squares. Nil for fewer than three
    /// pairs, or seen points in a line, which fix no map.
    static func fit(_ pairs: [Pair]) -> GazeCalibration? {
        guard pairs.count >= 3 else { return nil }
        let rows = pairs.map { [Double($0.seen.x), Double($0.seen.y), 1] }
        guard let x = solve(rows, pairs.map { Double($0.target.x) }),
              let y = solve(rows, pairs.map { Double($0.target.y) }) else { return nil }
        return GazeCalibration(xx: x[0], xy: x[1], x0: x[2], yx: y[0], yy: y[1], y0: y[2])
    }

    /// How far, in points, the corrected points land from their targets, as a root mean square.
    func error(over pairs: [Pair]) -> Double {
        guard !pairs.isEmpty else { return 0 }
        let squares = pairs.map { pair -> Double in
            let point = apply(pair.seen)
            return pow(point.x - pair.target.x, 2) + pow(point.y - pair.target.y, 2)
        }
        return sqrt(squares.reduce(0, +) / Double(pairs.count))
    }

    /// Solves the normal equations of rows · p ≈ values for the three unknowns, by Cramer's rule.
    private static func solve(_ rows: [[Double]], _ values: [Double]) -> [Double]? {
        let normal = (0..<3).map { i in (0..<3).map { j in zip(rows, rows).reduce(0) { $0 + $1.0[i] * $1.1[j] } } }
        let right = (0..<3).map { i in zip(rows, values).reduce(0) { $0 + $1.0[i] * $1.1 } }
        let whole = determinant(normal)
        guard abs(whole) > 1e-9 * max(1, abs(normal[0][0] * normal[1][1] * normal[2][2])) else { return nil }
        return (0..<3).map { column in
            let replaced = normal.enumerated().map { i, row in row.enumerated().map { j, value in j == column ? right[i] : value } }
            return determinant(replaced) / whole
        }
    }

    private static func determinant(_ m: [[Double]]) -> Double {
        m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
            - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
            + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
    }
}
