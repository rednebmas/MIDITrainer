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

    /// The page of the furthest note he has reached; the next page once everything on that one is played.
    func page(at time: TimeInterval) -> Int? {
        let targets = base.targets
        guard let reached = targets.last(where: { green.contains($0.id) }) else { return targets.first?.page }
        let pageDone = targets.filter { $0.page == reached.page }.allSatisfy { green.contains($0.id) || $0.beat < reached.beat }
        let next = targets.first { $0.page > reached.page }?.page
        return pageDone ? next ?? reached.page : reached.page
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
