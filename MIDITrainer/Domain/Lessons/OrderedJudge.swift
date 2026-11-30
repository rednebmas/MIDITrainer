import Foundation

/// Judges a run with the click off: the right notes in order turn green and timing is not judged.
nonisolated struct OrderedJudge: RunJudge {
    private let base: LessonTake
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
        guard let ended else { return [] }
        passes += 1
        return [judged(ended)]
    }

    mutating func advance(to time: TimeInterval) -> [JudgedPass] { [] }

    mutating func finish(at time: TimeInterval) -> [JudgedPass] {
        tracker.finishing(green: green(of:)).map { [judged($0)] } ?? []
    }

    func passNumber(at time: TimeInterval) -> Int { passes + 1 }

    /// The bar of the furthest note he has reached; the first bar of the next page once everything on that page is played.
    func bar(at time: TimeInterval) -> LessonBar? {
        let targets = base.targets
        guard let reached else { return base.bars.first }
        let pageDone = targets.filter { $0.page == reached.page }.allSatisfy { green.contains($0.id) || $0.beat < reached.beat }
        let next = base.bars.first { $0.page > reached.page }
        return (pageDone ? next : nil) ?? base.bars.first { $0.number == reached.bar }
    }

    /// With no click, the music is on the next note he has to play.
    func beat(at time: TimeInterval) -> Double? {
        guard let reached else { return nil }
        return base.targets.first { $0.beat > reached.beat }?.beat ?? reached.beat
    }

    /// The furthest note he has played in this time through.
    private var reached: LessonNote? {
        base.targets.last { green.contains($0.id) }
    }

    private func take(_ keys: [Int]) -> LessonTake {
        base.with(played: keys.map { LessonTake.Hit(midi: $0, beat: nil) })
    }

    private func green(of keys: [Int]) -> Set<String> {
        Set(verifier.verify(take(keys)).green)
    }

    private func judged(_ keys: [Int]) -> JudgedPass {
        let take = take(keys)
        return JudgedPass(take: take, verdict: verifier.verify(take))
    }
}
