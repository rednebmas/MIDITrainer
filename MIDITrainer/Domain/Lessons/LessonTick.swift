import Foundation

/// Where a section's timing ticks go: the row for one staff he plays, under one line of its music. The
/// coach's bundle finds the room for it (`lesson-bundle.md`, "ticks").
nonisolated struct LessonTickRow: Codable, Equatable, Sendable {
    let staff: Int
    let page: Int
    /// The first and the last bar of the line the row is under.
    let bars: [Int]
    let y: Double

    func isUnder(_ note: LessonNote) -> Bool {
        guard let first = bars.first, let last = bars.last else { return false }
        return note.staff == staff && note.page == page && note.bar >= first && note.bar <= last
    }
}

/// One tick on the page: the mark under the notes he strikes together, and how far from the click he struck them.
nonisolated struct LessonTick: Equatable, Sendable {
    let page: Int
    let x: Double
    let y: Double
    /// Seconds from the beat, negative when early: the mean of the notes he struck. Nil until he strikes one.
    var seconds: Double? = nil
    /// How close that was. Outside the window when any note of a chord was, since that note did not count.
    var band: TimingBand? = nil
    /// From the time through before the one he is on.
    var isFromBefore = false
    let window: Double

    /// His timing on the notes of the tick: the seconds each was off by, none for a note he has not struck.
    mutating func take(_ times: [Double]) {
        guard !times.isEmpty else { return }
        let mean = times.reduce(0, +) / Double(times.count)
        let isOutside = times.contains { TimingBand(seconds: $0, window: window) == .outside }
        seconds = mean
        band = isOutside ? .outside : TimingBand(seconds: mean, window: window)
    }
}

/// The letter that names a row of ticks where two hands each have one.
nonisolated struct LessonTickLabel: Equatable, Sendable {
    let page: Int
    let x: Double
    let y: Double
    let text: String
}

/// What of his timing is drawn on one page.
nonisolated struct LessonTickSheet: Equatable, Sendable {
    var ticks: [LessonTick] = []
    var labels: [LessonTickLabel] = []
}

nonisolated extension LessonSection {
    /// A row's letter stands this many note heads before the first note of its line.
    private static let headsBeforeTheRow = 2.5

    /// Whether the page has room for his timing under this music.
    var offersTiming: Bool { !(ticks ?? []).isEmpty }

    /// A tick for each group of `notes` he strikes together, the notes of what is being played, with his
    /// timing on it: this time through, or the one before where he has not played over it.
    func ticks(for notes: [LessonNote], timing: SectionTiming) -> [LessonTick] {
        let struck = Dictionary(grouping: notes.filter { $0.isTarget && !$0.grace }) { Strike(beat: $0.beat, staff: $0.staff) }
        return struck.values.compactMap { group in
            guard let head = group.min(by: { $0.rect.x < $1.rect.x }), let row = ticks?.first(where: { $0.isUnder(head) }) else { return nil }
            var tick = LessonTick(page: row.page, x: head.rect.x + head.rect.width / 2, y: row.y, window: timingWindow)
            let now = group.compactMap { timing.now[$0.id] }
            tick.take(now.isEmpty ? group.compactMap { timing.before[$0.id] } : now)
            tick.isFromBefore = now.isEmpty && tick.seconds != nil
            return tick
        }
        .sorted { ($0.page, $0.y, $0.x) < ($1.page, $1.y, $1.x) }
    }

    /// "R" and "L" before the rows of a line that two hands play, the upper staff's first.
    func tickLabels(for notes: [LessonNote]) -> [LessonTickLabel] {
        let rows = ticks ?? []
        guard Set(rows.map(\.staff)).count == 2, let upper = rows.map(\.staff).min() else { return [] }
        return rows.compactMap { row in
            guard let first = notes.filter(row.isUnder).map(\.rect.x).min() else { return nil }
            return LessonTickLabel(page: row.page, x: first - Self.headsBeforeTheRow * noteHeadWidth, y: row.y, text: row.staff == upper ? "R" : "L")
        }
    }

    /// How far down the ticks under `line` reach, or nil when it has none.
    func ticksBottom(ofLine line: LessonRect, onPage page: Int) -> Double? {
        let numbers = Set(bars.filter { $0.page == page && $0.rect.y == line.y }.map(\.number))
        let rows = (ticks ?? []).filter { $0.page == page && numbers.contains($0.bars.first ?? 0) }
        return rows.map(\.y).max().map { $0 + staffHeight * Self.rowBelow }
    }

    /// A row of ticks reaches this share of a staff under its middle.
    private static let rowBelow = 0.3

    private struct Strike: Hashable {
        let beat: Double
        let staff: Int
    }
}
