#if DEBUG
import Foundation

/// The pinches a launch asks for, because the Simulator has no second finger: `LESSON_DEMO_PINCH=2.5@0.3,0.2`
/// stretches the page 2.5 times about the point 0.3 across and 0.2 down it, three seconds after the lesson
/// opens. More of them, separated by `;`, follow three seconds apart. `0.5@0.3,0.2+2` keeps the fingers down
/// for two seconds more, to see the page as it is while pinched. It needs no demo player, so the page can be
/// one he has written on.
struct LessonDemoPinch {
    private static let gap = 3.0
    private static let moves = 15

    private let pinches: [(scale: Double, anchor: CGPoint, hold: Double)]

    init?(_ environment: [String: String]) {
        pinches = (environment["LESSON_DEMO_PINCH"] ?? "").split(separator: ";").compactMap { pinch in
            let numbers = pinch.split(whereSeparator: { "@,+".contains($0) }).compactMap { Double($0) }
            guard numbers.count >= 3 else { return nil }
            return (numbers[0], CGPoint(x: numbers[1], y: numbers[2]), numbers.count > 3 ? numbers[3] : 0)
        }
        if pinches.isEmpty { return nil }
    }

    func make(on model: LessonPageModel) {
        Task { [weak model] in
            for pinch in pinches {
                try? await Task.sleep(for: .seconds(Self.gap))
                model?.pinchBegan(at: pinch.anchor)
                for move in 1...Self.moves {
                    model?.pinched(by: 1 + (pinch.scale - 1) * Double(move) / Double(Self.moves))
                    try? await Task.sleep(for: .milliseconds(30))
                }
                try? await Task.sleep(for: .seconds(pinch.hold))
                model?.pinchEnded()
            }
        }
    }
}
#endif
