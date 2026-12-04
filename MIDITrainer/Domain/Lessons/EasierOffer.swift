import Foundation

/// The toast that offers an easier way once he has fallen short two times through in a row with the same hands:
/// the One clicking again when he has silenced it, else a lower tempo, else, at the lowest, one hand alone.
nonisolated struct EasierOffer: Equatable, Sendable {
    /// One time through, judged on the hands he played it with.
    struct Try: Equatable, Sendable {
        let hands: HandsPlayed
        let pass: LessonPass
    }

    enum Way: Equatable, Sendable {
        case clickTheOne
        case slower(Int)
        /// Nothing to tap: he takes a hand off himself, at the same tempo.
        case oneHand
    }

    static let shortInARow = 2
    /// The lowest tempo offered. Slower, the clicks are more than 1.2 seconds apart, where keeping time to them
    /// grows hardest (Bååth and Madison 2012), and Sam found 49 harder than 56 (2026-12-04).
    static let slowest = 50

    let tempo: Int
    let way: Way
    /// The bar he missed most often in those times through.
    let bar: Int?

    /// `tries` are the times through since he pressed play, oldest first. Those with the hands of the last one
    /// are weighed: the left hand alone played clean says nothing of the two together, and the other way round.
    init?(recent tries: [Try], tempo: Int) {
        guard let hands = tries.last?.hands else { return nil }
        let last = tries.filter { $0.hands == hands }.map(\.pass).suffix(Self.shortInARow)
        guard last.count == Self.shortInARow, last.allSatisfy({ !$0.clean && $0.clickOn && $0.tempo == tempo }),
              let way = Self.way(after: last.last, tempo: tempo, hands: hands) else { return nil }
        self.tempo = tempo
        self.way = way
        let misses = Dictionary(grouping: last.flatMap(\.missedBars), by: { $0 }).mapValues(\.count)
        bar = misses.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key
    }

    private static func way(after pass: LessonPass?, tempo: Int, hands: HandsPlayed) -> Way? {
        if pass?.metronome?.mutedBeats.contains(1) == true { return .clickTheOne }
        if tempo > slowest { return .slower(max(Int((Double(tempo) * 7 / 8).rounded()), slowest)) }
        return hands.staves.count > 1 ? .oneHand : nil
    }

    var message: String {
        let slipping = bar.map { "Bar \($0) keeps slipping" } ?? "Keeps slipping"
        return way == .clickTheOne ? "\(slipping) without the One" : "\(slipping) at ♩ \(tempo)"
    }
}
