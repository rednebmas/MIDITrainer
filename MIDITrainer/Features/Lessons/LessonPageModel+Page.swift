import Combine
import Foundation

/// What he does on the page itself: the tempo and click of a section, turning pages, picking out bars, asking Claude.
extension LessonPageModel {
    // MARK: Tempo and click

    /// The section the tempo controls act on: the one whose popover is open, else the one playing, else the last one touched.
    var tuned: LessonSection? { popover ?? runningSection ?? focus }

    var tempo: Int {
        tuned.map(book.tempo(of:)) ?? settingsStore.lessons.metronome.freeTempo
    }

    func shiftTempo(by amount: Int) {
        let value = min(max(tempo + amount, LessonSection.tempos.lowerBound), LessonSection.tempos.upperBound)
        guard let section = tuned else {
            settingsStore.lessons.metronome.freeTempo = value
            return
        }
        book.set(tempo: value, for: section)
        restartIfPlaying(section)
        metronome.retune()
    }

    /// Covers more beats of a section that has him read ahead, or fewer: as far as two full bars, or none at all.
    func shiftCovered(of section: LessonSection, by amount: Int) {
        guard let covered = book.covered(of: section) else { return }
        let changed = section.coverable(covered + amount)
        guard changed != covered else { return }
        book.set(covered: changed, for: section)
        restartIfPlaying(section)
    }

    /// Plays the section in another of its voicings, from the start if it is playing.
    func pick(voicing: String, for section: LessonSection) {
        guard voicing != book.voicing(of: section), section.voicingNames.contains(voicing) else { return }
        book.set(voicing: voicing, for: section)
        restartIfPlaying(section)
    }

    func toggleClick(of section: LessonSection) {
        book.set(clickOn: !book.clickOn(of: section), for: section)
        restartIfPlaying(section)
    }

    func openTime() {
        popover = nil
        showsTime = true
    }

    func openMetronome() {
        focus = tuned
        popover = nil
        showsMetronome = true
    }

    // MARK: Pages

    func turn(by pages: Int) {
        page = min(max(page + pages, 1), lesson.pages.count)
        popover = nil
    }

    /// On through the lesson (1) or back (-1). The page view carries it out, because it knows what is on screen.
    func step(_ direction: Int) {
        steps.send(direction)
    }

    func tapped(atX x: Double) {
        if x < Self.edge {
            step(-1)
        } else if x > 1 - Self.edge {
            step(1)
        } else {
            showsControls.toggle()
            popover = nil
        }
    }

    // MARK: Zoom

    func pinchBegan(at anchor: CGPoint) {
        pinch.begin(at: anchor)
    }

    func pinched(by scale: Double, moved travel: CGSize) {
        pinch.stretch(by: scale, moved: travel, on: zoom)
    }

    /// The page view keeps the point he pinched about where his fingers left it, because it knows what is on screen.
    func pinchEnded() {
        let old = zoom
        let travel = pinch.travel
        zoom = pinch.end(on: old)
        zooms.send((pinch.anchor, travel, old))
    }

    // MARK: Bars on repeat

    func hasBar(atX x: Double, y: Double) -> Bool {
        bar(atX: x, y: y) != nil
    }

    /// A drag or a long press on the music begins. Returns false when it did not start on a bar.
    func beginSelection(atX x: Double, y: Double) -> Bool {
        guard let found = bar(atX: x, y: y) else { return false }
        dragOrigin = (found.section, found.bar.number)
        selection = BarSelection(sectionId: found.section.id, from: found.bar.number, to: found.bar.number)
        return true
    }

    private func bar(atX x: Double, y: Double) -> (section: LessonSection, bar: LessonBar)? {
        lesson.bar(atX: x, y: y, onPage: page, preferring: [runningSection, focus].compactMap { $0 })
    }

    func extendSelection(toX x: Double, y: Double) {
        guard let origin = dragOrigin, let bar = origin.section.nearestBar(toX: x, y: y, onPage: page) else { return }
        selection = BarSelection(sectionId: origin.section.id, from: origin.bar, to: bar.number)
    }

    func endSelection() {
        guard let origin = dragOrigin else { return }
        dragOrigin = nil
        focus = origin.section
        restartIfPlaying(origin.section)
    }

    func clearSelection() {
        let section = selectedSection
        selection = nil
        if let section { restartIfPlaying(section) }
    }

    var selectedSection: LessonSection? {
        selection.flatMap { lesson.section($0.sectionId) }
    }

    // MARK: Ask Claude

    var questionContext: LessonQuestion.Context {
        var context = LessonQuestion.Context(lesson: lesson, page: page)
        if let selection, let section = selectedSection { context.bars = (section, selection) }
        if let last = book.results.last(where: { $0.pass != nil }), let pass = last.pass, let section = lesson.section(last.targetId) {
            context.lastPass = (section, pass)
        }
        return context
    }
}
