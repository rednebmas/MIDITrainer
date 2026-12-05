import Foundation

/// The click a section is played to.
protocol SectionClick: AnyObject {
    /// How long before a run's first click the click must be started.
    var lead: TimeInterval { get }
    func play(_ loop: LessonLoop)
    /// The run goes on at the tempo of `loop`: the click carries on from the beat it is on.
    func retime(_ loop: LessonLoop)
    func stop()
}

/// The keyboard playing a run's written notes, for him to hear and play along with.
protocol SectionKeyboard: AnyObject {
    /// Plays `notes` on the grid of `loop`, time through after time through, in place of anything it was playing.
    func play(_ notes: [LessonNote], on loop: LessonLoop)
    /// The run goes on at the tempo of `loop`: the notes carry on from the beat they are on.
    func retime(_ loop: LessonLoop)
    /// Lets go of every key it has sounding.
    func stop()
}

/// Keeps the keyboard on the grid the music of a run is on, when the run has it play along.
final class RunAccompanist {
    private let keyboard: SectionKeyboard?
    /// The grid the keyboard is playing the notes on.
    private var loop: LessonLoop?

    init(_ keyboard: SectionKeyboard?) {
        self.keyboard = keyboard
    }

    /// The keyboard plays the notes where the music is: from the first One, and from the top again when he
    /// plays the start again and the music goes back there with him.
    func follow(_ run: SectionPlayer.Run, on loop: LessonLoop?) {
        guard run.playAlong, let loop, loop != self.loop else { return }
        self.loop = loop
        keyboard?.play(run.notes, on: loop)
    }

    func retime(_ loop: LessonLoop) {
        guard self.loop != nil else { return }
        self.loop = loop
        keyboard?.retime(loop)
    }

    func stop() {
        guard loop != nil else { return }
        loop = nil
        keyboard?.stop()
    }
}
