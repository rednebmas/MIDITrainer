import Foundation

/// How far one phrase has been learned, and when it is next asked.
///
/// A phrase is learned in chunks no longer than the melody-length setting. The first chunk is
/// asked alone. Each later chunk is asked alone, then joined to everything before it, so the
/// run from the first note grows until it is the whole phrase. A step that is passed (no wrong
/// note on the first playthrough) moves the phrase on; a missed step is asked again.
nonisolated struct LearningProgress: Equatable {
    let phraseId: String
    /// Leading notes passed as one run.
    var chainEnd = 0
    /// End of the chunk after `chainEnd` once it has been passed alone; no further than
    /// `chainEnd` while it hasn't.
    var chunkEnd = 0
    /// Questions to wait before the next ask. Zero while the next step has not been asked yet.
    var gap = 0
    var questionsWaited = 0

    var isWaiting: Bool { gap > 0 }
    var isDue: Bool { isWaiting && questionsWaited >= gap }
    var questionsUntilDue: Int { max(gap - questionsWaited, 0) }

    func isLearned(noteCount: Int) -> Bool {
        chainEnd >= noteCount
    }

    /// The notes to ask next.
    func step(noteCount: Int, maxLength: Int) -> Range<Int> {
        if isLearned(noteCount: noteCount) { return 0..<noteCount }
        if chunkEnd > chainEnd { return 0..<min(chunkEnd, noteCount) }
        let remaining = noteCount - chainEnd
        let chunks = Int((Double(remaining) / Double(max(maxLength, 1))).rounded(.up))
        let size = Int((Double(remaining) / Double(chunks)).rounded(.up))
        return chainEnd..<(chainEnd + size)
    }

    /// Applies the result of asking `step`. `unit` is the clearance setting: a missed step and a
    /// newly finished phrase wait one unit, and a finished phrase then climbs the same ladder as
    /// every other queue.
    mutating func record(passed: Bool, step: Range<Int>, noteCount: Int, unit: Int) {
        questionsWaited = 0
        let wasLearned = isLearned(noteCount: noteCount)
        guard passed else {
            gap = wasLearned ? ClearanceLadder.failed(current: gap, unit: unit) : unit
            return
        }
        guard !wasLearned else {
            gap = ClearanceLadder.passed(current: gap, unit: unit)
            return
        }
        advance(past: step)
        gap = isLearned(noteCount: noteCount) ? unit : 0
    }

    private mutating func advance(past step: Range<Int>) {
        if step.lowerBound == 0 {
            chainEnd = max(chainEnd, step.upperBound)
            chunkEnd = chainEnd
        } else if step.lowerBound == chainEnd {
            chunkEnd = step.upperBound
        }
    }
}
