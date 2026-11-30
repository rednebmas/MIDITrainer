import Foundation

/// A pass that has ended, with what counted in it.
nonisolated struct JudgedPass: Equatable, Sendable {
    let take: LessonTake
    let verdict: LessonVerdict
}

/// Follows one run of a section: which notes are green now, and each pass as it ends.
nonisolated protocol RunJudge {
    var green: Set<String> { get }
    mutating func strike(_ midi: Int, at time: TimeInterval) -> [JudgedPass]
    mutating func advance(to time: TimeInterval) -> [JudgedPass]
    /// The run is being stopped: a pass whose last notes are already down still counts.
    mutating func finish(at time: TimeInterval) -> [JudgedPass]
    func passNumber(at time: TimeInterval) -> Int
    /// The bar the music has reached, so the app can scroll the page to its line.
    func bar(at time: TimeInterval) -> LessonBar?
    /// The page to show, which can be turned to before the music reaches it.
    func page(at time: TimeInterval) -> Int?
    /// The beat the music is on, counted from the start of the section, for covering what he must already
    /// have read. Nil until he has come in.
    func beat(at time: TimeInterval) -> Double?
}

nonisolated extension RunJudge {
    func page(at time: TimeInterval) -> Int? {
        bar(at: time)?.page
    }
}

nonisolated extension LessonTake {
    func with(played: [Hit]) -> LessonTake {
        var take = self
        take.played = played
        return take
    }

    var targets: [LessonNote] { notes.filter(\.isTarget) }
}
