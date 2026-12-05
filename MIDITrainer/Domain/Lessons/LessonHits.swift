import Foundation

/// Every key struck during a timed run, and which of them belong to each time through.
nonisolated struct LessonHits: Equatable, Sendable {
    private struct Key: Equatable, Sendable {
        let midi: Int
        let time: TimeInterval
    }

    /// A grace note may come this many beats before its beat, as the written-notes verifier allows.
    static let graceLeadBeats = 0.5

    private var keys: [Key] = []

    mutating func strike(midi: Int, at time: TimeInterval) {
        keys.append(Key(midi: midi, time: time))
    }

    /// The keys of one time through, placed in section beats. A key just before the One still counts for the
    /// pass it leads into, and one just after the last beat for the pass it finishes, so each appears in both.
    func played(inPass pass: Int, of loop: LessonLoop, window: TimeInterval) -> [LessonTake.Hit] {
        let start = Double(pass) * loop.length
        let end = start + loop.length + loop.beats(window)
        return keys(from: pass, of: loop, window: window)
            .map { (midi: $0.midi, loopBeat: loop.loopBeat(at: $0.time)) }
            .filter { $0.loopBeat <= end }
            .map { LessonTake.Hit(midi: $0.midi, beat: loop.firstBeat + $0.loopBeat - start) }
    }

    /// Whether he has come in on a time through, the notes that lead into it included.
    func hasBegun(pass: Int, of loop: LessonLoop, window: TimeInterval) -> Bool {
        !keys(from: pass, of: loop, window: window).isEmpty
    }

    /// Only the keys struck before `time`.
    func before(_ time: TimeInterval) -> LessonHits {
        var earlier = self
        earlier.keys.removeAll { $0.time >= time }
        return earlier
    }

    /// Whether he struck nothing from `start` up to `end`.
    func isSilent(from start: TimeInterval, to end: TimeInterval) -> Bool {
        !keys.contains { $0.time >= start && $0.time < end }
    }

    /// The loop goes on at another tempo: every key stays on the beat it was struck on.
    mutating func move(from old: LessonLoop, to new: LessonLoop) {
        keys = keys.map { Key(midi: $0.midi, time: new.time(ofLoopBeat: old.loopBeat(at: $0.time))) }
    }

    mutating func forget(before pass: Int, of loop: LessonLoop) {
        let cutoff = loop.time(ofLoopBeat: Double(pass) * loop.length - loop.beatsPerBar)
        keys.removeAll { $0.time < cutoff }
    }

    private func keys(from pass: Int, of loop: LessonLoop, window: TimeInterval) -> [Key] {
        let earliest = loop.time(ofLoopBeat: Double(pass) * loop.length - Self.graceLeadBeats) - window
        return keys.filter { $0.time >= earliest }
    }
}
