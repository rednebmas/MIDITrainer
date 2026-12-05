import Foundation

/// His timing on each note, drawn under it while a section plays to the click. Sam asked for it on 2026-12-05,
/// to know whether his rhythm is good or only just inside the window. It is his to switch for each section,
/// in its tempo panel: off, unless the lesson turns it on for an exercise about when a note lands.
extension LessonPageModel {
    /// Switches it on or off for a section, from the start if the section is playing.
    func toggleTiming(of section: LessonSection) {
        book.set(timing: !book.timing(of: section), for: section)
        restartIfPlaying(section)
    }

    /// Whether his timing will be drawn when he presses play: with the click off there is no beat to hold it to.
    func showsTiming(_ section: LessonSection) -> Bool {
        book.timing(of: section) && book.clickOn(of: section)
    }

    /// What the tempo panel says under the switch when something stands in the way.
    func timingCaption(of section: LessonSection) -> String? {
        book.clickOn(of: section) ? nil : "Only with the click on"
    }

    /// The ticks to draw on a page: a mark under each note of what he is playing, or last played, with his
    /// timing shown, and his timing on it.
    func ticks(onPage page: Int) -> LessonTickSheet {
        guard let timed = player.timed else { return LessonTickSheet() }
        return LessonTickSheet(
            ticks: timed.section.ticks(for: timed.notes, timing: timed.timing).filter { $0.page == page },
            labels: timed.section.tickLabels(for: timed.notes).filter { $0.page == page }
        )
    }

    /// A toast at the foot of the screen takes up this much of it.
    private static let toastRoom = 110.0

    /// Whether his timing is drawn at the foot of a screen of `size`, where a toast would stand over it.
    func ticksAreAtTheFoot(of size: CGSize) -> Bool {
        guard let lowest = ticks(onPage: page).ticks.map(\.y).max() else { return false }
        let layout = LessonPageLayout(container: size, aspect: lesson.pages[page - 1].aspect, zoom: zoom)
        return layout.screenY(of: lowest, scrolledTo: top) > size.height - Self.toastRoom
    }

    /// How the time through before the one he is on went, for the pill at the top. Nil until one has ended.
    var timingVerdict: TimingVerdict? {
        guard let run = player.run, let timed = player.timed else { return nil }
        return TimingVerdict(seconds: Array(timed.timing.before.values), window: run.section.timingWindow)
    }
}
