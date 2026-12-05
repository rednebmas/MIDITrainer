#if DEBUG
import CoreGraphics
import Foundation

/// One line of the gaze log: where his eyes are on the page and which bar that is, beside what is playing.
struct GazeReading {
    let model: LessonPageModel
    let point: CGPoint?
    let raw: CGPoint?
    let sheet: CGRect

    var line: GazeLog.Line {
        var line = GazeLog.Line(lesson: model.lesson.id, page: model.page, face: point != nil)
        line.playing = model.runningSection?.id
        line.musicBar = model.player.musicBar?.number
        line.repeating = model.selection?.label
        line.raw = raw.map { [Int($0.x.rounded()), Int($0.y.rounded())] }
        guard let point else { return line }
        line.screen = [Int(point.x.rounded()), Int(point.y.rounded())]
        guard let fraction = onPage(point) else { return line }
        line.onPage = [Double(fraction.x), Double(fraction.y)].map { ($0 * 1000).rounded() / 1000 }
        let looking = model.lesson.bar(atX: fraction.x, y: fraction.y, onPage: model.page, preferring: preferred)
        line.lookingSection = looking?.section.id
        line.lookingBar = looking?.bar.number
        line.nearestBar = preferred.first?.nearestBar(toX: fraction.x, y: fraction.y, onPage: model.page)?.number
        return line
    }

    private var preferred: [LessonSection] {
        [model.runningSection ?? model.focus ?? model.sections(onPage: model.page).first].compactMap { $0 }
    }

    private func onPage(_ point: CGPoint) -> CGPoint? {
        guard sheet.width > 0, sheet.height > 0, sheet.contains(point) else { return nil }
        return CGPoint(x: (point.x - sheet.minX) / sheet.width, y: (point.y - sheet.minY) / sheet.height)
    }
}
#endif
