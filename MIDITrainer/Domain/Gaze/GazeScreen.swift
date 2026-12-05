import CoreGraphics
import Foundation
import simd

/// Where a gaze meets the screen, before calibration. The camera's space is ARKit's: x runs along the long
/// side of the device from the front camera away from it, y across it, and z out of the screen toward him.
/// The camera sits just beyond the edge that is the top in portrait, as on Sam's iPad Pro.
nonisolated struct GazeScreen: Equatable {
    enum Orientation: String, Codable {
        case portrait
        case portraitUpsideDown
        case landscapeLeft
        case landscapeRight
    }

    /// The screen in points, as the interface is turned.
    let size: CGSize
    let orientation: Orientation
    /// An iPad Pro's 264 pixels an inch are 132 points, about 5200 a meter.
    var pointsPerMeter = 5200.0
    /// How far the camera is beyond the edge of the screen.
    var cameraInset = 30.0

    /// Where the line from `origin` through `toward`, both in the camera's space, crosses the screen's plane:
    /// meters along x and y. It is the line, not the ray, so which way ARKit points z does not matter. Nil only
    /// when the line runs along the screen.
    static func crossing(from origin: SIMD3<Double>, toward: SIMD3<Double>) -> CGPoint? {
        let direction = toward - origin
        guard abs(direction.z) > 1e-6 else { return nil }
        let point = origin + (-origin.z / direction.z) * direction
        return CGPoint(x: point.x, y: point.y)
    }

    /// The screen point, as the interface is turned, of a point in the camera's plane.
    func point(atCamera camera: CGPoint) -> CGPoint {
        let width = min(size.width, size.height)
        let height = max(size.width, size.height)
        let upright = CGPoint(x: width / 2 + camera.y * pointsPerMeter, y: -cameraInset + camera.x * pointsPerMeter)
        switch orientation {
        case .portrait: return upright
        case .portraitUpsideDown: return CGPoint(x: width - upright.x, y: height - upright.y)
        case .landscapeLeft: return CGPoint(x: height - upright.y, y: upright.x)
        case .landscapeRight: return CGPoint(x: upright.y, y: width - upright.x)
        }
    }
}
