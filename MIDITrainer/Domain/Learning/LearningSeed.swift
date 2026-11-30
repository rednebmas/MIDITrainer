import Foundation

/// The generation seed of a learning question. It names the phrase by a hash of its stable id
/// and holds the excerpt's first note and length, so the same seed means the same excerpt
/// however the deck around it changes.
nonisolated struct LearningSeed: Equatable {
    let phraseKey: UInt64
    let range: Range<Int>

    init(phraseId: String, range: Range<Int>) {
        phraseKey = Self.key(for: phraseId)
        self.range = range
    }

    init(seed: UInt64) {
        phraseKey = seed >> 16
        let start = Int((seed >> 8) & 0xFF)
        range = start..<(start + Int(seed & 0xFF))
    }

    var seed: UInt64 {
        phraseKey << 16 | UInt64(range.lowerBound) << 8 | UInt64(range.count)
    }

    /// 48 bits of FNV-1a over the phrase id.
    static func key(for phraseId: String) -> UInt64 {
        let hash = phraseId.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
        return (hash ^ (hash >> 48)) & 0xFFFF_FFFF_FFFF
    }
}
