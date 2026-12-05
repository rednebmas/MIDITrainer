import Foundation

/// The keyboard playing a section's notes for him to hear and play along with: Sam asked for it on 2026-12-05,
/// for a rhythm he could not work out from the page. It is his to switch on for each section, in its tempo panel.
extension LessonPageModel {
    /// Switches it on or off for a section, from the start if the section is playing.
    func togglePlayAlong(of section: LessonSection) {
        book.set(playAlong: !book.playAlong(of: section), for: section)
        restartIfPlaying(section)
    }

    /// Whether the keyboard will play a section's notes when he presses play.
    func playsAlong(_ section: LessonSection) -> Bool {
        book.playAlong(of: section) && playAlongObstacle(of: section) == nil
    }

    /// What the tempo panel says under the switch: what stands in the way, or what a pass with it on is worth.
    func playAlongCaption(of section: LessonSection) -> String? {
        playAlongObstacle(of: section) ?? (book.playAlong(of: section) ? "Passes with it fill no dot" : nil)
    }

    /// Why the keyboard would not play a section's notes, in a few words: there is none to send them to, or
    /// no click to play them on. Nil when it would.
    private func playAlongObstacle(of section: LessonSection) -> String? {
        if metronome.outputName == nil { return "No MIDI keyboard" }
        return book.clickOn(of: section) ? nil : "Only with the click on"
    }
}
