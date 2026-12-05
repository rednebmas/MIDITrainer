#if DEBUG
import Foundation

/// The press of play a demo launch asks for: `LESSON_DEMO_PLAY=<section id>`, on `LESSON_DEMO_BARS=5-8` put
/// on repeat first, with the click off for `LESSON_DEMO_CLICK=off`, at `LESSON_DEMO_TEMPO=72`, and stopped
/// again after `LESSON_DEMO_STOP=<seconds>`.
struct LessonDemoPress {
    private static let delay = 1.5

    let section: LessonSection
    let bars: BarSelection?
    let clickOff: Bool
    let tempo: Int?
    let stopAfter: Double?

    init?(_ environment: [String: String], lesson: LessonBundle) {
        guard let section = environment["LESSON_DEMO_PLAY"].flatMap({ lesson.section($0) }) else { return nil }
        self.section = section
        let ends = (environment["LESSON_DEMO_BARS"] ?? "").split(separator: "-").compactMap { Int($0) }
        bars = ends.count == 2 ? BarSelection(sectionId: section.id, from: ends[0], to: ends[1]) : nil
        clickOff = environment["LESSON_DEMO_CLICK"] == "off"
        tempo = environment["LESSON_DEMO_TEMPO"].flatMap { Int($0) }.flatMap { LessonSection.tempos.contains($0) ? $0 : nil }
        stopAfter = environment["LESSON_DEMO_STOP"].flatMap(Double.init)
    }

    func make(on model: LessonPageModel) {
        Task { [weak model] in
            try? await Task.sleep(for: .seconds(Self.delay))
            if let model { press(on: model) }
            guard let stopAfter else { return }
            try? await Task.sleep(for: .seconds(stopAfter))
            model?.stop()
        }
    }

    /// The section as the launch asks for it, then play.
    func press(on model: LessonPageModel) {
        if let bars { model.selection = bars }
        if clickOff { model.book.set(clickOn: false, for: section) }
        if let tempo { model.book.set(tempo: tempo, for: section) }
        model.play(section)
    }
}
#endif
