import Foundation

/// How far from the click the notes that counted were struck.
nonisolated struct ClickDistance: Equatable, Sendable {
    private static let reachBeats = 0.5

    /// Typical distance, in milliseconds.
    let typicalMs: Double
    /// Typical signed distance: negative when he is ahead of the click.
    let leadMs: Double

    init?(take: LessonTake, green: [String]) {
        guard take.clickOn else { return nil }
        let counted = Set(green)
        let offsets = take.notes
            .filter { counted.contains($0.id) && $0.isTarget && !$0.grace }
            .compactMap { Self.offset(of: $0, in: take) }
        guard let lead = Self.median(offsets), let typical = Self.median(offsets.map(abs)) else { return nil }
        typicalMs = typical
        leadMs = lead
    }

    private static func offset(of note: LessonNote, in take: LessonTake) -> Double? {
        let beats = take.played
            .filter { ($0.midi - note.midi) % 12 == 0 }
            .compactMap { $0.beat.map { $0 - note.beat } }
            .filter { abs($0) <= reachBeats }
        return beats.min { abs($0) < abs($1) }.map { $0 * 60_000 / take.tempo }
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }
}
