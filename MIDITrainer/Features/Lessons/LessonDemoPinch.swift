#if DEBUG
import CoreGraphics
import Foundation

/// The pinches a launch asks for, because the Simulator has no second finger: `LESSON_DEMO_PINCH=2.5@0.3,0.2`
/// stretches the page 2.5 times about the point 0.3 across and 0.2 down it, three seconds after the lesson
/// opens. More of them, separated by `;`, follow three seconds apart. `0.5@0.3,0.2+2` keeps the fingers down
/// for two seconds more, to see the page as it is while pinched. `2.5@0.3,0.2>-400,150` carries the page 400
/// points to the left and 150 down as it stretches, as two fingers that move would. It needs no demo player,
/// so the page can be one he has written on.
struct LessonDemoPinch {
    private static let gap = 3.0
    private static let moves = 15

    private let pinches: [(scale: Double, anchor: CGPoint, travel: CGSize, hold: Double)]

    init?(_ environment: [String: String]) {
        pinches = (environment["LESSON_DEMO_PINCH"] ?? "").split(separator: ";").compactMap { pinch in
            let parts = pinch.split(separator: "+")
            let numbers = (parts.first ?? "").split(whereSeparator: { "@,>".contains($0) }).compactMap { Double($0) }
            guard numbers.count >= 3 else { return nil }
            let travel = numbers.count > 4 ? CGSize(width: numbers[3], height: numbers[4]) : .zero
            return (numbers[0], CGPoint(x: numbers[1], y: numbers[2]), travel, parts.count > 1 ? Double(parts[1]) ?? 0 : 0)
        }
        if pinches.isEmpty { return nil }
    }

    func make(on model: LessonPageModel) {
        Task { [weak model] in
            for pinch in pinches {
                try? await Task.sleep(for: .seconds(Self.gap))
                model?.pinchBegan(at: pinch.anchor)
                for move in 1...Self.moves {
                    let done = Double(move) / Double(Self.moves)
                    let travel = CGSize(width: pinch.travel.width * done, height: pinch.travel.height * done)
                    model?.pinched(by: 1 + (pinch.scale - 1) * done, moved: travel)
                    try? await Task.sleep(for: .milliseconds(30))
                }
                try? await Task.sleep(for: .seconds(pinch.hold))
                model?.pinchEnded()
            }
        }
    }
}
#endif
