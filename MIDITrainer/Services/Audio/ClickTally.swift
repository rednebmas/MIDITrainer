import Foundation

/// Counts what became of the clicks of one run through the speaker. Each change returns a line for the audio
/// log when it is one worth keeping, so a silent click shows there as dropped, or as scheduled and never played.
nonisolated struct ClickTally: Equatable, Sendable {
    /// Clicks scheduled with none played before the log is told.
    static let unheard = 8
    /// How long after its time a click that played is reported. One reported outside this was cancelled.
    static let reportWindow = -0.1...0.5

    private(set) var run = 0
    private(set) var scheduled = 0
    private(set) var played = 0
    private(set) var dropped = 0

    mutating func schedule() -> String? {
        scheduled += 1
        guard scheduled == Self.unheard, played == 0 else { return nil }
        return "\(scheduled) clicks scheduled and none has reached the speaker"
    }

    /// The player reports a click done `late` seconds after its time. Stopping the player reports every click
    /// still waiting, so one of a run that has ended, or far from its time, is not counted.
    mutating func play(inRun run: Int, late: TimeInterval) -> String? {
        guard run == self.run, Self.reportWindow.contains(late) else { return nil }
        played += 1
        return played == 1 ? "the first click reached the speaker" : nil
    }

    mutating func drop() -> String? {
        dropped += 1
        return dropped == 1 ? "click dropped: the engine is not running" : nil
    }

    mutating func end() -> String? {
        defer { self = ClickTally(run: run + 1) }
        guard scheduled + dropped > 0 else { return nil }
        return "click run ended: \(scheduled) scheduled, \(played) reached the speaker, \(dropped) dropped"
    }
}
