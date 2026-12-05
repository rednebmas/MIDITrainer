import Foundation

/// Judges a run with the click off: the right notes in order turn green and timing is not judged.
nonisolated struct OrderedJudge: RunJudge {
    private var base: LessonTake
    private let verifier: LessonVerifier
    private var tracker: OrderedPassTracker
    private var passes = 0
    private(set) var green: Set<String> = []

    init(take: LessonTake, verifier: LessonVerifier) {
        base = take
        self.verifier = verifier
        tracker = OrderedPassTracker(targets: take.targets)
    }

    mutating func strike(_ midi: Int, at time: TimeInterval) -> [JudgedPass] {
        let ended = tracker.strike(midi, green: green(of:))
        green = green(of: tracker.played)
        if case .pass = ended { passes += 1 }
        return ended.map(judged) ?? []
    }

    mutating func advance(to time: TimeInterval) -> [JudgedPass] { [] }

    mutating func finish(at time: TimeInterval) -> [JudgedPass] {
        tracker.stopped(green: green(of:)).map(judged) ?? []
    }

    /// Nothing holds him to the tempo, so the time through he is in goes on.
    mutating func retime(to tempo: Double, at time: TimeInterval) -> [JudgedPass] {
        base.tempo = tempo
        return []
    }

    func passNumber(at time: TimeInterval) -> Int { passes + 1 }

    /// The bar of the furthest note he has reached; the first bar of the next page once everything on that page is played.
    func bar(at time: TimeInterval) -> LessonBar? {
        let targets = base.targets
        guard let reached = reached(in: green) else { return base.bars.first }
        let pageDone = targets.filter { $0.page == reached.page }.allSatisfy { green.contains($0.id) || $0.beat < reached.beat }
        let next = base.bars.first { $0.page > reached.page }
        return (pageDone ? next : nil) ?? base.bars.first { $0.number == reached.bar }
    }

    /// With no click, the music is on the next note he has to play.
    func beat(at time: TimeInterval) -> Double? {
        guard let reached = reached(in: green) else { return nil }
        return base.targets.first { $0.beat > reached.beat }?.beat ?? reached.beat
    }

    /// The furthest note he has played in a time through whose green notes are `green`.
    private func reached(in green: Set<String>) -> LessonNote? {
        base.targets.last { green.contains($0.id) }
    }

    /// The bar he left a time through on: that of the first note he had still to play, from the furthest he
    /// had reached on, so a chord he had half played keeps him on its bar. The first bar when nothing counted.
    private func bar(leftWith green: Set<String>) -> Int? {
        guard let reached = reached(in: green) else { return base.targets.first?.bar ?? base.bars.first?.number }
        return (base.targets.first { $0.beat >= reached.beat && !green.contains($0.id) } ?? reached).bar
    }

    private func take(_ keys: [Int]) -> LessonTake {
        base.with(played: keys.map { LessonTake.Hit(midi: $0, beat: nil) })
    }

    private func green(of keys: [Int]) -> Set<String> {
        Set(verifier.verify(take(keys)).green)
    }

    private func judged(_ ended: OrderedPassTracker.Ended) -> [JudgedPass] {
        let take = take(ended.keys)
        let verdict = verifier.verify(take)
        guard case .left = ended else { return [JudgedPass(take: take, verdict: verdict)] }
        return bar(leftWith: Set(verdict.green)).map { [JudgedPass(take: take, verdict: verdict, leftAtBar: $0)] } ?? []
    }
}
