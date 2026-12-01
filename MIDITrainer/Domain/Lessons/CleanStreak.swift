import Foundation

/// Clean passes in a row since he pressed play, bars on repeat included. A pass that falls short starts the
/// count again.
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

    /// Counts a pass that has ended, and returns the count when it is one to mark: every `goal` clean passes
    /// in a row, and none when `goal` is 0.
    mutating func take(clean: Bool, goal: Int) -> Int? {
        count = clean ? count + 1 : 0
        return goal > 0 && count > 0 && count.isMultiple(of: goal) ? count : nil
    }

    /// The dots while bars repeat: one for each pass of `goal`, filling as the streak builds. A streak that
    /// reached it stays full until the next clean pass starts a new row.
    func dots(goal: Int) -> SectionProgress {
        SectionProgress(needed: goal, done: count == 0 ? 0 : (count - 1) % goal + 1)
    }
}
