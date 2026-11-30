import Foundation

/// Judges a run played to the click: a note counts when it lands in time, and a pass ends with the loop.
nonisolated struct TimedJudge: RunJudge {
    /// The page turns this many beats before the music reaches it, so he can read ahead.
    private static let pageTurnLeadBeats = 1.0

    let loop: LessonLoop
    private let base: LessonTake
    private let verifier: LessonVerifier
    private var hits = LessonHits()
    private var judged = 0
    private var shownPass = 1
    private(set) var green: Set<String> = []

    init(loop: LessonLoop, take: LessonTake, verifier: LessonVerifier) {
        self.loop = loop
        base = take
        self.verifier = verifier
    }

    private var reach: Double { loop.beats(base.window) }

    mutating func strike(_ midi: Int, at time: TimeInterval) -> [JudgedPass] {
        hits.strike(midi: midi, loopBeat: loop.loopBeat(at: time))
        refresh(at: time)
        return []
    }

    mutating func advance(to time: TimeInterval) -> [JudgedPass] {
        var ended: [JudgedPass] = []
        while loop.loopBeat(at: time) >= Double(judged + 1) * loop.length + reach {
            ended += judgeNext()
        }
        if passNumber(at: time) != shownPass { refresh(at: time) }
        return ended
    }

    mutating func finish(at time: TimeInterval) -> [JudgedPass] {
        var ended = advance(to: time)
        let lastStrike = base.targets.map(\.beat).max() ?? loop.firstBeat + loop.length
        let reached = loop.firstBeat + loop.loopBeat(at: time) - Double(judged) * loop.length
        if reached >= lastStrike + reach { ended += judgeNext() }
        return ended
    }

    func passNumber(at time: TimeInterval) -> Int {
        max(loop.pass(atLoopBeat: loop.loopBeat(at: time)), 0) + 1
    }

    func bar(at time: TimeInterval) -> LessonBar? {
        let ahead = max(loop.loopBeat(at: time) + Self.pageTurnLeadBeats, 0)
        let beat = loop.sectionBeat(ofLoopBeat: ahead)
        return base.bars.last { $0.beat <= beat } ?? base.bars.first
    }

    private func take(_ pass: Int) -> LessonTake {
        base.with(played: hits.played(inPass: pass, of: loop, window: base.window))
    }

    private mutating func refresh(at time: TimeInterval) {
        shownPass = passNumber(at: time)
        green = Set(verifier.verify(take(shownPass - 1)).green)
    }

    /// A time through in which he played nothing is not a pass. Keys that only lead into the next one don't count.
    private mutating func judgeNext() -> [JudgedPass] {
        let take = take(judged)
        judged += 1
        hits.forget(before: judged, of: loop)
        let ownEnd = loop.firstBeat + loop.length - LessonHits.graceLeadBeats - reach
        guard take.played.contains(where: { ($0.beat ?? 0) < ownEnd }) else { return [] }
        return [JudgedPass(take: take, verdict: verifier.verify(take))]
    }
}
