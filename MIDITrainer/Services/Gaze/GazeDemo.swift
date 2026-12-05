#if DEBUG
import Foundation
import UIKit

/// Eyes for the Simulator, which has no face camera: launch with `GAZE_DEMO=1`. While a section plays they
/// rest on the bar after the one the music is on, as a reader's eyes run ahead; otherwise they read the page's
/// bars one after another, and during a calibration they look at its dots. Each guess is off by as much as the camera's are. `GAZE_DEMO=blind` never sees eyes.
final class GazeDemo: GazeSource {
    static var isRequested: Bool { ProcessInfo.processInfo.environment["GAZE_DEMO"] != nil }
    private static var isBlind: Bool { ProcessInfo.processInfo.environment["GAZE_DEMO"] == "blind" }

    private static let rate = 30.0
    private static let secondsPerBar = 1.5
    private static let wobble = 30.0

    var onGaze: ((CGPoint?) -> Void)?
    private weak var model: LessonPageModel?
    private let sheet: () -> CGRect
    private var timer: Timer?
    private var started = Date()
    private var generator = SeededGenerator(seed: 11)

    init(model: LessonPageModel, sheet: @escaping () -> CGRect) {
        self.model = model
        self.sheet = sheet
    }

    func start() {
        started = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1 / Self.rate, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.look() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func look() {
        guard !Self.isBlind, let point = model?.gaze.step?.target ?? onPage() else { return onGaze?(nil) ?? () }
        let wobble = { [self] in Double.random(in: -Self.wobble...Self.wobble, using: &generator) }
        onGaze?(CGPoint(x: point.x + wobble(), y: point.y + wobble()))
    }

    private func onPage() -> CGPoint? {
        guard let rect = target() else { return nil }
        let frame = sheet()
        return CGPoint(x: frame.minX + (rect.x + rect.width / 2) * frame.width, y: frame.minY + (rect.y + rect.height / 2) * frame.height)
    }

    private func target() -> LessonRect? {
        guard let model else { return nil }
        let section = model.runningSection ?? model.focus ?? model.sections(onPage: model.page).first ?? model.lesson.sections.first
        let bars = (model.player.run?.bars ?? section?.bars ?? []).filter { $0.page == model.page }
        guard !bars.isEmpty else { return nil }
        if let music = model.player.musicBar, let index = bars.firstIndex(of: music) {
            return bars[min(index + 1, bars.count - 1)].rect
        }
        return bars[Int(Date().timeIntervalSince(started) / Self.secondsPerBar) % bars.count].rect
    }
}
#endif
