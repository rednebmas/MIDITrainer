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

    func start() {
        session.delegate = self
        let configuration = ARFaceTrackingConfiguration()
        configuration.isLightEstimationEnabled = false
        session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }

    func stop() {
        session.pause()
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let face = frame.anchors.lazy.compactMap { $0 as? ARFaceAnchor }.first { $0.isTracked }
        let crossing = face.flatMap { Self.crossing(of: $0, seenFrom: frame.camera.transform) }
        MainActor.assumeIsolated { self.saw(crossing) }
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        let reason = error.localizedDescription
        MainActor.assumeIsolated { GazeLog.shared.event("camera failed: \(reason)") }
    }

    private func saw(_ crossing: CGPoint?) {
        guard let crossing, let screen = GazeScene.current else { return onGaze?(nil) ?? () }
        onGaze?(screen.point(atCamera: crossing))
    }

    private nonisolated static func crossing(of face: ARFaceAnchor, seenFrom camera: simd_float4x4) -> CGPoint? {
        let toCamera = camera.inverse * face.transform
        let eyes = (face.leftEyeTransform.columns.3 + face.rightEyeTransform.columns.3) / 2
        let origin = toCamera * eyes
        let target = toCamera * SIMD4<Float>(face.lookAtPoint, 1)
        return GazeScreen.crossing(from: meters(origin), toward: meters(target))
    }

    private nonisolated static func meters(_ point: SIMD4<Float>) -> SIMD3<Double> {
        SIMD3(Double(point.x), Double(point.y), Double(point.z))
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
