import Foundation

/// Clean passes in a row since he pressed play, bars on repeat included, each judged on the hands he played.
/// A pass that falls short starts the count again, and one clean with other hands starts a row of its own.
nonisolated struct CleanStreak: Equatable, Sendable {
    /// A streak that has just reached the number he set, or that many again on top: what the toast says.
    struct Mark: Equatable, Sendable {
        let count: Int
        /// What he played: the section's name, or the bars on repeat.
        let name: String
        /// The bars on repeat it was played on, if any.
        var bars: BarSelection? = nil

        var title: String { count == 1 ? "Clean pass" : "\(count) in a row" }
        var detail: String { "Nice work · \(name)" }
    }

    private(set) var count = 0
    private var hands: HandsPlayed?

    /// Counts a pass that has ended, and returns the count when it is one to mark: every `goal` clean passes
    /// in a row, and none when `goal` is 0. Nil is a pass in which nothing he struck could be placed.
    mutating func take(_ tried: EasierOffer.Try?, goal: Int) -> Int? {
        guard let tried, tried.pass.clean else {
            count = 0
            return nil
        }
        count = tried.hands == hands ? count + 1 : 1
        hands = tried.hands
        return goal > 0 && count.isMultiple(of: goal) ? count : nil
    }

    /// The dots while bars repeat: one for each pass of `goal`, filling as the streak builds. A streak that
    /// reached it stays full until the next clean pass starts a new row.
    func dots(goal: Int) -> SectionProgress {
        SectionProgress(needed: goal, done: count == 0 ? 0 : (count - 1) % goal + 1)
    }
}
