import Foundation

/// The toast that offers a lower tempo once he has fallen short two times through in a row.
nonisolated struct SlowerTempoOffer: Equatable, Sendable {
    static let shortInARow = 2
    static let slowest = 30

    let tempo: Int
    let slower: Int
    /// The bar he missed most often in those times through.
    let bar: Int?

    /// `tries` are the times through since he pressed play that he played with every hand, oldest first.
    init?(recent tries: [LessonPass], tempo: Int) {
        let last = tries.suffix(Self.shortInARow)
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
