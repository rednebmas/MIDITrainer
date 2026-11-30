import Foundation

/// Every key struck during a timed run, and which of them belong to each time through.
nonisolated struct LessonHits: Equatable, Sendable {
    /// A grace note may come this many beats before its beat, as the written-notes verifier allows.
    static let graceLeadBeats = 0.5

    private(set) var hits: [(midi: Int, loopBeat: Double)] = []

    static func == (lhs: LessonHits, rhs: LessonHits) -> Bool {
        lhs.hits.elementsEqual(rhs.hits) { $0.midi == $1.midi && $0.loopBeat == $1.loopBeat }
    }

    mutating func strike(midi: Int, loopBeat: Double) {
        hits.append((midi, loopBeat))
    }

    /// The keys of one time through, placed in section beats. A key just before the One still counts for the
    /// pass it leads into, and one just after the last beat for the pass it finishes, so each appears in both.
    func played(inPass pass: Int, of loop: LessonLoop, window: TimeInterval) -> [LessonTake.Hit] {
        let reach = loop.beats(window)
        let start = Double(pass) * loop.length
        return hits
            .filter { $0.loopBeat >= start - Self.graceLeadBeats - reach && $0.loopBeat <= start + loop.length + reach }
            .map { LessonTake.Hit(midi: $0.midi, beat: loop.firstBeat + $0.loopBeat - start) }
    }

    mutating func forget(before pass: Int, of loop: LessonLoop) {
        let cutoff = Double(pass) * loop.length - loop.beatsPerBar
        hits.removeAll { $0.loopBeat < cutoff }
    }
}
