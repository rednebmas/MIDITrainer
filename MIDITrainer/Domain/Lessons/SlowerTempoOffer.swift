import Foundation

/// The toast that offers a lower tempo once he has fallen short several passes in a row.
nonisolated struct SlowerTempoOffer: Equatable, Sendable {
    static let shortPassesInARow = 3
    static let slowest = 30

    let tempo: Int
    let slower: Int
    /// The bar he missed most often in those passes.
    let bar: Int?

    init?(recent passes: [LessonPass], tempo: Int) {
        let last = passes.suffix(Self.shortPassesInARow)
        let slower = max(Int((Double(tempo) * 7 / 8).rounded()), Self.slowest)
        guard last.count == Self.shortPassesInARow, last.allSatisfy({ !$0.clean && $0.clickOn && $0.tempo == tempo }),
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
