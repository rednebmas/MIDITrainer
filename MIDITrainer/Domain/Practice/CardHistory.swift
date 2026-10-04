import Foundation

/// Everything the card-history sheet shows about one melody (identified by
/// seed): every asking, its clearance-ladder curve, and when it's due again.
struct CardHistory: Equatable {
    let seed: UInt64
    let sourceTitle: String?
    let askings: [CardAsking]
    let clearanceCurve: [MistakeClearanceEvent]
    let dueInQuestions: Int?
}
