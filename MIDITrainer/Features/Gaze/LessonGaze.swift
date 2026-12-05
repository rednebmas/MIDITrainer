#if DEBUG
import Combine
import SwiftUI

/// Where his eyes are on a lesson page, to find out whether they can tell which bar he means to play.
/// Debug builds only. A soft light follows his eyes, and every tenth of a second goes in the gaze log beside
/// the bar the music is on. The camera runs only while a lesson is open with this turned on.
final class LessonGaze: ObservableObject {
    private static let onKey = "gaze.on"
    private static let logEvery = 0.1

    static var isAvailable: Bool { GazeTracker.isSupported || GazeDemo.isRequested }

    @Published private(set) var isOn: Bool
    @Published private(set) var point: CGPoint?
    /// A larger, slower light that trails the point.
    @Published private(set) var halo: CGPoint?
    @Published private(set) var step: GazeCalibrationRun.Step?
    /// Whether the camera sees where his eyes point right now.
    @Published private(set) var seesEyes = false
    /// The last calibration saw too little of his eyes to fit.
    @Published private(set) var calibrationFailed = false
    /// How far, in points, the calibration left the dots from where it put his eyes.
    @Published private(set) var calibrationError: Double?
    /// Where the page is on the screen.
    var sheetFrame: CGRect = .zero

    private weak var model: LessonPageModel?
    private var source: GazeSource?
    private var filter = GazeFilter()
    private var haloFilter = GazeFilter(steadyCutoff: 0.15, speedGain: 0.00002)
    private var calibration: (run: GazeCalibrationRun, started: Double)?
    private var lastLogged = 0.0
    private var cached: (key: String, value: GazeCalibration?)?

    init(model: LessonPageModel) {
        self.model = model
        isOn = UserDefaults.standard.bool(forKey: Self.onKey)
    }

    var isCalibrated: Bool { GazeDemo.isRequested || saved != nil }

    func toggle() {
        isOn.toggle()
        UserDefaults.standard.set(isOn, forKey: Self.onKey)
        if isOn { resume() } else { suspend() }
    }

    func resume() {
        guard isOn, Self.isAvailable, source == nil, let model else { return }
        let source: GazeSource = GazeDemo.isRequested ? GazeDemo(model: model) { [weak self] in self?.sheetFrame ?? .zero } : GazeTracker()
        source.onGaze = { [weak self] in self?.saw($0) }
        self.source = source
        source.start()
        GazeLog.shared.event("on", orientation: GazeScene.current?.orientation.rawValue)
        if !isCalibrated { calibrate() }
    }

    func suspend() {
        guard let source else { return }
        source.stop()
        self.source = nil
        calibration = nil
        step = nil
        seesEyes = false
        point = nil
        halo = nil
        GazeLog.shared.event("off")
    }

    func calibrate() {
        guard source != nil, let screen = GazeScene.current else { return }
        model?.showsControls = false
        calibrationFailed = false
        calibration = (GazeCalibrationRun(screen: screen.size), CACurrentMediaTime())
        step = calibration?.run.step(at: 0)
    }

    func cancelCalibration() {
        calibration = nil
        step = nil
    }

    private func saw(_ raw: CGPoint?) {
        let now = CACurrentMediaTime()
        if seesEyes != (raw != nil) { seesEyes = raw != nil }
        if calibration != nil { return calibrating(raw, at: now) }
        guard let raw else { return lost(at: now) }
        let seen = (saved ?? .identity).apply(raw)
        point = filter.filter(seen, at: now)
        halo = haloFilter.filter(seen, at: now)
        log(at: now, raw: seen)
    }

    private func lost(at now: Double) {
        point = nil
        halo = nil
        filter.reset()
        haloFilter.reset()
        log(at: now)
    }

    private func calibrating(_ raw: CGPoint?, at now: Double) {
        guard var calibration else { return }
        let elapsed = now - calibration.started
        if let raw { calibration.run.gather(raw, at: elapsed) }
        self.calibration = calibration
        step = calibration.run.step(at: elapsed)
        if step == nil { finish(calibration.run) }
    }

    private func finish(_ run: GazeCalibrationRun) {
        calibration = nil
        let pairs = run.pairs
        guard let fitted = GazeCalibration.fit(pairs) else {
            calibrationFailed = true
            return GazeLog.shared.event("calibration failed: eyes seen at \(pairs.count) of 5 dots")
        }
        saved = fitted
        calibrationError = fitted.error(over: pairs)
        filter.reset()
        haloFilter.reset()
        GazeLog.shared.event("calibrated", errorPoints: calibrationError, orientation: GazeScene.current?.orientation.rawValue)
    }

    /// The calibration for the way the screen is turned now: each way has its own.
    private var saved: GazeCalibration? {
        get {
            let key = calibrationKey
            if let cached, cached.key == key { return cached.value }
            let value = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(GazeCalibration.self, from: $0) }
            cached = (key, value)
            return value
        }
        set {
            UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: calibrationKey)
            cached = (calibrationKey, newValue)
        }
    }

    private var calibrationKey: String {
        "gaze.calibration.\(GazeScene.current?.orientation.rawValue ?? "portrait")"
    }

    private func log(at now: Double, raw: CGPoint? = nil) {
        guard now - lastLogged >= Self.logEvery, let model else { return }
        lastLogged = now
        GazeLog.shared.write(GazeReading(model: model, point: point, raw: raw, sheet: sheetFrame).line)
    }
}
#endif
