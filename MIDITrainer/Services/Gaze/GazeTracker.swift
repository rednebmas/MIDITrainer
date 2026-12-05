#if DEBUG
import ARKit
import UIKit

/// Where on the screen he is looking, before calibration: nil while no face is seen.
protocol GazeSource: AnyObject {
    var onGaze: ((CGPoint?) -> Void)? { get set }
    func start()
    func stop()
}

/// The front camera's face tracking: the ray from between his eyes to where ARKit says they point, met with
/// the screen's plane. Only the TrueDepth camera can do it, and nothing it sees is kept.
final class GazeTracker: NSObject, GazeSource, ARSessionDelegate {
    static var isSupported: Bool { ARFaceTrackingConfiguration.isSupported }

    var onGaze: ((CGPoint?) -> Void)?
    private let session = ARSession()
    private var tally = GazeCameraTally()

    func start() {
        session.delegate = self
        let configuration = ARFaceTrackingConfiguration()
        configuration.isLightEstimationEnabled = false
        session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }

    func stop() {
        session.pause()
        tally = GazeCameraTally()
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let faces = frame.anchors.compactMap { $0 as? ARFaceAnchor }
        let face = faces.first { $0.isTracked }
        let ray = face.map { Self.ray(of: $0, seenFrom: frame.camera.transform) }
        let crossing = ray.flatMap { GazeScreen.crossing(from: $0.origin, toward: $0.target) }
        let seen = GazeCameraTally.Frame(faces: faces.count, tracked: face != nil, ray: ray, crossing: crossing)
        MainActor.assumeIsolated {
            self.tally.add(seen)
            self.saw(crossing)
        }
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        let reason = error.localizedDescription
        MainActor.assumeIsolated { GazeLog.shared.event("camera failed: \(reason)") }
    }

    private func saw(_ crossing: CGPoint?) {
        guard let crossing, let screen = GazeScene.current else { return onGaze?(nil) ?? () }
        onGaze?(screen.point(atCamera: crossing))
    }

    /// From between his eyes to where ARKit says they point, in the camera's space.
    private nonisolated static func ray(of face: ARFaceAnchor, seenFrom camera: simd_float4x4) -> (origin: SIMD3<Double>, target: SIMD3<Double>) {
        let toCamera = camera.inverse * face.transform
        let eyes = (face.leftEyeTransform.columns.3 + face.rightEyeTransform.columns.3) / 2
        return (meters(toCamera * eyes), meters(toCamera * SIMD4<Float>(face.lookAtPoint, 1)))
    }

    private nonisolated static func meters(_ point: SIMD4<Float>) -> SIMD3<Double> {
        SIMD3(Double(point.x), Double(point.y), Double(point.z))
    }
}

/// What the camera saw, written to the gaze log every two seconds, so a light that never shows can be traced
/// to no face, a face not tracked, or a gaze that never met the screen.
struct GazeCameraTally {
    struct Frame {
        let faces: Int
        let tracked: Bool
        let ray: (origin: SIMD3<Double>, target: SIMD3<Double>)?
        let crossing: CGPoint?
    }

    private static let every = 2.0
    private var frames = 0
    private var faces = 0
    private var tracked = 0
    private var crossings = 0
    private var last: Frame?
    private var since = CACurrentMediaTime()

    mutating func add(_ frame: Frame) {
        frames += 1
        faces += frame.faces > 0 ? 1 : 0
        tracked += frame.tracked ? 1 : 0
        crossings += frame.crossing != nil ? 1 : 0
        if frame.ray != nil { last = frame }
        guard CACurrentMediaTime() - since >= Self.every else { return }
        GazeLog.shared.event(summary)
        self = GazeCameraTally()
    }

    private var summary: String {
        var text = "camera: \(frames) frames, \(faces) with a face, \(tracked) tracked, \(crossings) met the screen"
        if let ray = last?.ray {
            text += ", eyes at \(Self.show(ray.origin)), looking at \(Self.show(ray.target))"
        }
        if let crossing = last?.crossing {
            text += ", meets the screen at \(Self.show(SIMD3(crossing.x, crossing.y, 0)))"
        }
        return text
    }

    private static func show(_ point: SIMD3<Double>) -> String {
        "(" + [point.x, point.y, point.z].map { String(format: "%.3f", $0) }.joined(separator: ", ") + ")"
    }
}

/// The screen as the interface is turned right now.
enum GazeScene {
    static var current: GazeScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return nil }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        return GazeScreen(
            size: scene.coordinateSpace.bounds.size, orientation: orientation(scene.effectiveGeometry.interfaceOrientation),
            pointsPerMeter: isPad ? 5200 : 6000
        )
    }

    private static func orientation(_ orientation: UIInterfaceOrientation) -> GazeScreen.Orientation {
        switch orientation {
        case .portraitUpsideDown: .portraitUpsideDown
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        default: .portrait
        }
    }
}
#endif
