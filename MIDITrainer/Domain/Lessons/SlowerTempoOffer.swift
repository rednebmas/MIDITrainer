import Foundation

/// The toast that offers a lower tempo once he has fallen short two times through in a row with the same hands.
nonisolated struct SlowerTempoOffer: Equatable, Sendable {
    /// One time through, judged on the hands he played it with.
    struct Try: Equatable, Sendable {
        let hands: HandsPlayed
        let pass: LessonPass
    }

    static let shortInARow = 2
    static let slowest = 30

    let tempo: Int
    let slower: Int
    /// The bar he missed most often in those times through.
    let bar: Int?

    /// `tries` are the times through since he pressed play, oldest first. Those with the hands of the last one
    /// are weighed: the left hand alone played clean says nothing of the two together, and the other way round.
    init?(recent tries: [Try], tempo: Int) {
        let last = tries.filter { $0.hands == tries.last?.hands }.map(\.pass).suffix(Self.shortInARow)
        let slower = max(Int((Double(tempo) * 7 / 8).rounded()), Self.slowest)
        guard last.count == Self.shortInARow, last.allSatisfy({ !$0.clean && $0.clickOn && $0.tempo == tempo }),
              slower < tempo else { return nil }
        self.tempo = tempo
        self.slower = slower
        let misses = Dictionary(grouping: last.flatMap(\.missedBars), by: { $0 }).mapValues(\.count)
        bar = misses.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key
    }

    var message: String {
        bar.map { "Bar \($0) keeps slipping at ♩ \(tempo)" } ?? "Keeps slipping at ♩ \(tempo)"
    }
}
