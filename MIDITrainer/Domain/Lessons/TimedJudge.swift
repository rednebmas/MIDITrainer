import Foundation

/// Judges a run played to the click: a note counts when it lands in time, and a pass ends the moment its last
/// notes are down, or with the loop when they are not.
/// His first notes are the start: until he comes in, after the count-in or after a time through in which he
/// played nothing, the loop waits a bar at a time. Once he is in it never waits, but he can start it again:
/// after a bar in which he missed a note, the first notes of the hands he is playing make the bar he strikes
/// them in the first.
/// A time through he leaves that way, by stopping, or by changing the tempo partway through it, is no pass: it
/// is returned with the bar he left it at.
/// While the keyboard plays the notes for him to hear, the music has come in without him and the loop waits
/// for nobody (`waits`).
nonisolated struct TimedJudge: RunJudge {
    /// The page scrolls to a new line this many beats before the music reaches it, so he can read ahead.
    private static let lineLeadBeats = 1.0
    /// Through this many bars of a time through, the start played again is followed at once.
    private static let barsStartedAgainAtOnce = 2
    /// After them it takes a rest first. A key struck no later than this many beats into the bar before is
    /// the mistake he stopped at, and does not break the rest.
    private static let restFromBeat = 0.5

    private(set) var loop: LessonLoop
    /// The page turns this many beats before the music reaches the next one.
    private let pageLeadBeats: Double
    private var base: LessonTake
    /// The section's first notes, which are struck together. A grace note among them is left out: he may.
    private let opening: [LessonNote]
    private let verifier: LessonVerifier
    private var hits = LessonHits()
    private var judged = 0
    /// The time through already reported because its last notes were down before the loop came round.
    private var reported: Int?
    private let waits: Bool
    private var isWaiting: Bool
    private var shownPass = 1
    /// The staves he got a note right on in the time through before the one he is on.
    private var stavesBefore: Set<Int> = []
    private(set) var green: Set<String> = []
    private(set) var timings: [String: Double] = [:]
    /// Reads his timing on each note, when it is shown.
    private var probe: TimingProbe?

    init(
        loop: LessonLoop, take: LessonTake, verifier: LessonVerifier, pageLeadBeats: Double = 1, waits: Bool = true,
        showsTiming: Bool = false
    ) {
        self.loop = loop
        probe = showsTiming ? TimingProbe() : nil
        self.pageLeadBeats = pageLeadBeats
        self.waits = waits
        isWaiting = waits
        base = take
        let firstBeat = take.targets.map(\.beat).min()
        let first = take.targets.filter { $0.beat == firstBeat }
        opening = first.contains { !$0.grace } ? first.filter { !$0.grace } : first
        self.verifier = verifier
    }

    private var reach: Double { loop.beats(base.window) }

    mutating func strike(_ midi: Int, at time: TimeInterval) -> [JudgedPass] {
        wait(until: time)
        let left = startAgain(with: midi, at: time)
        isWaiting = false
        hits.strike(midi: midi, at: time)
        refresh(at: time)
        return left + reportIfClosed()
    }

    mutating func advance(to time: TimeInterval) -> [JudgedPass] {
        wait(until: time)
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
        ended += reached >= lastStrike + reach ? judgeNext() : left(at: bar(at: time, ahead: 0))
        return ended
    }

    /// The loop and every key he has struck stay on the beat they are on, and the beats after it come at the
    /// new tempo. A time through he had played in is handed back as one he left, at the tempo he played it
    /// at, and the rest of it is no pass. One he has yet to play in will be played at the new tempo alone.
    mutating func retime(to tempo: Double, at time: TimeInterval) -> [JudgedPass] {
        let ended = advance(to: time)
        let left = left(at: bar(at: time, ahead: 0))
        if !left.isEmpty { reported = judged }
        let retimed = loop.retimed(to: tempo, at: time)
        hits.move(from: loop, to: retimed)
        loop = retimed
        base.tempo = tempo
        probe?.forget()
        refresh(at: time)
        return ended + left
    }

    func passNumber(at time: TimeInterval) -> Int {
        max(loop.pass(atLoopBeat: loop.loopBeat(at: time)), 0) + 1
    }

    func bar(at time: TimeInterval) -> LessonBar? {
        bar(at: time, ahead: Self.lineLeadBeats)
    }

    func page(at time: TimeInterval) -> Int? {
        bar(at: time, ahead: pageLeadBeats)?.page
    }

    func beat(at time: TimeInterval) -> Double? {
        beat(at: time, ahead: 0)
    }

    /// The bar the music will be in `lead` beats from now. Until it starts, that is the first bar.
    private func bar(at time: TimeInterval, ahead lead: Double) -> LessonBar? {
        guard let beat = beat(at: time, ahead: lead) else { return base.bars.first }
        return base.bars.last { $0.beat <= beat } ?? base.bars.first
    }

    /// The beat the music will be on `lead` beats from now, once he has come in and the count-in is over.
    private func beat(at time: TimeInterval, ahead lead: Double) -> Double? {
        let reached = loop.loopBeat(at: time)
        guard !isWaiting, reached >= 0 else { return nil }
        return loop.sectionBeat(ofLoopBeat: reached + lead)
    }

    private func take(_ pass: Int) -> LessonTake {
        base.with(played: hits.played(inPass: pass, of: loop, window: base.window))
    }

    /// Moves the loop on by every whole bar that has gone by since his first note was due.
    private mutating func wait(until time: TimeInterval) {
        let bars = barsGoneBy(at: time)
        if isWaiting, bars >= 1 { loop = loop.delayed(byBars: bars) }
    }

    /// The loop beat the first notes of the time through he is on are written on.
    private var firstNote: Double {
        Double(judged) * loop.length + (opening.first?.beat ?? loop.firstBeat) - loop.firstBeat
    }

    /// The loop beat from which a key can be one of the first notes of the time through he is on.
    private var due: Double {
        firstNote - LessonHits.graceLeadBeats - reach
    }

    /// How many whole bars have gone by since his first note was due in the time through he is on.
    private func barsGoneBy(at time: TimeInterval) -> Int {
        Int(((loop.loopBeat(at: time) - due) / loop.beatsPerBar).rounded(.down))
    }

    /// Playing the start again starts the music again. After a bar in which he missed a note, the key that
    /// completes the first notes, struck as they would be if the bar they fall in were the first, makes that bar
    /// the first, unless they are all written there too. One key of an opening chord is only a wrong note.
    /// Past the bars where that is followed at once, it takes a rest first: the further in he is, the more a
    /// start he did not mean costs him. The run he left is no pass, as with the click off, and is returned.
    private mutating func startAgain(with midi: Int, at time: TimeInterval) -> [JudgedPass] {
        let bars = barsGoneBy(at: time)
        guard !isWaiting, base.bars.indices.contains(bars - 1), missed(base.bars[bars - 1]) else { return [] }
        let top = loop.delayed(byBars: bars)
        let hands = hands(before: top.time(ofLoopBeat: due))
        guard hasRested(before: top, bars: bars, hands: hands) else { return [] }
        let isStart = starts(for: hands).contains { !isWritten($0, at: time) && opens(top, $0, with: midi, at: time) }
        guard isStart else { return [] }
        let run = left(at: base.bars.indices.contains(bars) ? base.bars[bars] : base.bars.last)
        loop = top
        reported = nil
        return run
    }

    /// The first notes that start the music again: all of them, or those of the hands he is playing, so a hand
    /// he is leaving out is not waited for.
    private func starts(for hands: Set<Int>) -> [[LessonNote]] {
        let his = opening.filter { hands.contains($0.staff) }
        return his.isEmpty || his.count == opening.count ? [opening] : [opening, his]
    }

    /// The hands he is playing: the staves he got a note right on with the keys struck before `time` in the
    /// time through he is on or, when those got none right, in the one before. The keys of the start he is
    /// striking now are left out, because one of them can be a right note of the bar the music is on.
    private func hands(before time: TimeInterval) -> Set<Int> {
        let played = hits.before(time).played(inPass: judged, of: loop, window: base.window)
        let now = base.targets.staves(green: verifier.verify(base.with(played: played)).green)
        return now.isEmpty ? stavesBefore : now
    }

    /// Whether he may start again in the bar that is the first on `top`, `bars` into the time through he is on:
    /// at once in its first bars, and after them only when he has rested. A rest is the bar before with nothing
    /// struck, or with nothing struck after its first beat where notes of `hands` are written: a key on that
    /// beat is the mistake he stopped at. Silence under a note he holds for the bar is no rest.
    private func hasRested(before top: LessonLoop, bars: Int, hands: Set<Int>) -> Bool {
        guard bars >= Self.barsStartedAgainAtOnce else { return true }
        let bar = base.bars[bars - 1]
        let leftOut = base.targets.contains {
            $0.bar == bar.number && $0.beat >= bar.beat + Self.restFromBeat && (hands.isEmpty || hands.contains($0.staff))
        }
        let from = leftOut ? firstNote - top.beatsPerBar + Self.restFromBeat : due - top.beatsPerBar
        return hits.isSilent(from: top.time(ofLoopBeat: from), to: top.time(ofLoopBeat: due))
    }

    /// Whether `notes` are all written where a key struck at `time` falls, so that striking them is that bar.
    private func isWritten(_ notes: [LessonNote], at time: TimeInterval) -> Bool {
        notes.allSatisfy { !lit(by: $0.midi, at: time, on: loop).isEmpty }
    }

    /// Whether a key struck at `time` completes `first`, the first notes of the time through he would be on,
    /// on `loop`: they are all down with it and were not without it, so no later key of that bar is taken
    /// for the start.
    private func opens(_ loop: LessonLoop, _ first: [LessonNote], with midi: Int, at time: TimeInterval) -> Bool {
        var keys = hits
        let wasDown = areDown(first, keys, on: loop)
        keys.strike(midi: midi, at: time)
        return !wasDown && areDown(first, keys, on: loop)
    }

    private func areDown(_ notes: [LessonNote], _ keys: LessonHits, on loop: LessonLoop) -> Bool {
        let green = verifier.verify(base.with(played: keys.played(inPass: judged, of: loop, window: base.window))).green
        return Set(green).isSuperset(of: notes.map(\.id))
    }

    /// The time through he is on, judged as far as he got, when he leaves it at `bar`. Nothing when it had
    /// already ended for him, or when he had played nothing in it.
    private func left(at bar: LessonBar?) -> [JudgedPass] {
        guard reported != judged, let bar else { return [] }
        let take = take(judged)
        let verdict = verifier.verify(take)
        guard hasPlayed(in: take, verdict) else { return [] }
        return [JudgedPass(take: take, verdict: verdict, leftAtBar: bar.number)]
    }

    /// Whether he played in a time through: a note of it counted, or he struck a key from the window of its
    /// first beat on and before the notes that only lead into the next. A key ahead of that window which counts
    /// for nothing is the end of the time through before, such as its last note in the loop's last half beat.
    private func hasPlayed(in take: LessonTake, _ verdict: LessonVerdict) -> Bool {
        let first = loop.firstBeat - reach
        let leadIn = loop.firstBeat + loop.length - LessonHits.graceLeadBeats - reach
        let isOwn = { (beat: Double) in beat >= first && beat < leadIn }
        return !verdict.green.isEmpty || take.played.contains { isOwn($0.beat ?? 0) }
    }

    /// Whether he missed a written note of `bar`: wrong, late or not played.
    private func missed(_ bar: LessonBar) -> Bool {
        base.targets.contains { $0.bar == bar.number && !green.contains($0.id) }
    }

    /// The notes a key struck at `time` turns green by itself on `loop`, in whichever time through it belongs to.
    private func lit(by midi: Int, at time: TimeInterval, on loop: LessonLoop) -> Set<String> {
        var lone = LessonHits()
        lone.strike(midi: midi, at: time)
        let beat = loop.loopBeat(at: time)
        let passes = Set([beat - reach, beat + LessonHits.graceLeadBeats + reach].map(loop.pass(atLoopBeat:)))
        return Set(passes.flatMap { verifier.verify(base.with(played: lone.played(inPass: $0, of: loop, window: base.window))).green })
    }

    private mutating func refresh(at time: TimeInterval) {
        if shownPass != passNumber(at: time) { probe?.forget() }
        shownPass = passNumber(at: time)
        let take = take(shownPass - 1)
        green = Set(verifier.verify(take).green)
        var reading = probe
        timings = reading?.timings(in: take, by: verifier) ?? [:]
        probe = reading
    }

    /// The time through he is on ends for him the moment its last notes are down: those of the hands he is playing.
    private mutating func reportIfClosed() -> [JudgedPass] {
        guard reported != judged else { return [] }
        let take = take(judged)
        let verdict = verifier.verify(take)
        let closing = base.targets.closing(green: verdict.green)
        guard !closing.isEmpty, closing.allSatisfy({ verdict.green.contains($0.id) }) else { return [] }
        reported = judged
        return [JudgedPass(take: take, verdict: verdict)]
    }

    /// A time through in which he played nothing is not a pass, and the loop waits for him after it.
    private mutating func judgeNext() -> [JudgedPass] {
        let take = take(judged)
        let verdict = verifier.verify(take)
        let wasReported = reported == judged
        stavesBefore = base.targets.staves(green: verdict.green)
        judged += 1
        hits.forget(before: judged, of: loop)
        guard hasPlayed(in: take, verdict) else {
            isWaiting = waits && !hits.hasBegun(pass: judged, of: loop, window: base.window)
            return []
        }
        return wasReported ? [] : [JudgedPass(take: take, verdict: verdict)]
    }
}
