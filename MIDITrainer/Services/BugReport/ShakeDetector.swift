import CoreMotion
import UIKit

final class ShakeDetector {
    private let motion = CMMotionManager()
    private let queue = OperationQueue()
    private let onShake: () -> Void

    private let peakThreshold: Double = 2.5
    private let requiredPeaks = 4
    private let refractoryPeriod: TimeInterval = 0.15
    private let windowDuration: TimeInterval = 1.5
    private let cooldown: TimeInterval = 1.0

    private var peakTimes: [TimeInterval] = []
    private var lastPeakTime: TimeInterval = 0
    private var lastFireTime: TimeInterval = 0

    init(onShake: @escaping () -> Void) {
        self.onShake = onShake
        queue.qualityOfService = .utility
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(start), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(stop), name: UIApplication.willResignActiveNotification, object: nil)
    }

    @objc func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 50.0
        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let data else { return }
            let a = data.userAcceleration
            let magnitude = sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
            let timestamp = data.timestamp
            Task { @MainActor in self?.process(magnitude: magnitude, timestamp: timestamp) }
        }
    }

    @objc private func stop() {
        motion.stopDeviceMotionUpdates()
        peakTimes.removeAll()
        lastPeakTime = 0
    }

    private func process(magnitude: Double, timestamp: TimeInterval) {
        guard magnitude >= peakThreshold, timestamp - lastPeakTime >= refractoryPeriod else { return }
        lastPeakTime = timestamp
        peakTimes.append(timestamp)
        peakTimes.removeAll { timestamp - $0 > windowDuration }
        guard peakTimes.count >= requiredPeaks, timestamp - lastFireTime > cooldown else { return }
        lastFireTime = timestamp
        peakTimes.removeAll()
        onShake()
    }
}
