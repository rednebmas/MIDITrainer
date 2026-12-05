import Foundation

/// A pass that has ended, or a time through he left before its end, with what counted in it.
nonisolated struct JudgedPass: Equatable, Sendable {
    let take: LessonTake
    let verdict: LessonVerdict
    /// The bar the music was on when he left this time through. Nil for a pass, which he played to its end.
    var leftAtBar: Int? = nil
}

/// Follows one run of a section: which notes are green now, each pass as it ends, and each time through
/// he leaves before its end.
nonisolated protocol RunJudge {
    var green: Set<String> { get }
    /// Seconds from its beat for each written note he struck a key for in the time through he is on, negative
    /// when early. Empty when his timing is not shown, and with the click off, where there is no beat.
    var timings: [String: Double] { get }
    mutating func strike(_ midi: Int, at time: TimeInterval) -> [JudgedPass]
    mutating func advance(to time: TimeInterval) -> [JudgedPass]
    /// The run is being stopped: a pass whose last notes are already down still counts, and a time through
    /// he is partway into is one he left.
    mutating func finish(at time: TimeInterval) -> [JudgedPass]
    /// The tempo changes while he plays, and the music stays on the beat it is on. To the click, a time
    /// through he had already played in was not held to one tempo, so it is one he left.
    mutating func retime(to tempo: Double, at time: TimeInterval) -> [JudgedPass]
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
    var timings: [String: Double] { [:] }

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

nonisolated extension Array where Element == LessonNote {
    /// The hands he is playing: the staves with a note among `green`.
    func staves(green: some Sequence<String>) -> Set<Int> {
        let green = Set(green)
        return Set(filter { green.contains($0.id) }.map(\.staff))
    }

    /// The last notes of the hands he is playing, those with a note among `green`, so a hand played alone is done
    /// at its own last notes. Every hand's, before he has a note right. A grace note is never one of them.
    func closing(green: some Sequence<String>) -> [LessonNote] {
        let hands = staves(green: green)
        let his = filter { !$0.grace && (hands.isEmpty || hands.contains($0.staff)) }
        let lastBeat = his.map(\.beat).max()
        return his.filter { $0.beat == lastBeat }
    }
}
