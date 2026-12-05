import Foundation

/// How close to the click a note was struck: within the inner third of the window, further out, at its edge,
/// or outside it, where the note did not count.
nonisolated enum TimingBand: Equatable, Sendable {
    case tight, near, edge, outside

    private static let tightShare = 0.35
    private static let nearShare = 0.7
    /// A note that counted is never shown outside the window for a rounding of its time.
    private static let rounding = 1e-6

    init(seconds: Double, window: Double) {
        let share = abs(seconds) / max(window, .leastNonzeroMagnitude) - Self.rounding
        self = share <= Self.tightShare ? .tight : share <= Self.nearShare ? .near : share <= 1 ? .edge : .outside
    }
}

/// Finds how far from its beat he struck each written note, by asking the section's verifier what each key
/// lights by itself. A verifier is a pure function of the take, so nothing about how it matches keys to notes
/// has to be known here: a key belongs to the notes it turns green alone, and a key that turns none green
/// belongs to the notes it would with twice the window, where it is a miss on that side.
nonisolated struct TimingProbe: Sendable {
    private struct Reading: Sendable {
        let note: String
        let beats: Double
        let counted: Bool

        /// A key that counted is the note's before one that did not, and then the nearer one.
        func isBetter(than other: Reading?) -> Bool {
            guard let other else { return true }
            return counted != other.counted ? counted : abs(beats) < abs(other.beats)
        }
    }

    /// A key struck up to this many windows from a note is still that note's, as a miss.
    private static let reach = 2.0

    /// What each key was found to belong to, so that a key is asked about once.
    private var known: [LessonTake.Hit: [Reading]] = [:]

    /// Seconds from its beat for each written note he struck a key for, negative when early. A grace note has
    /// no beat of its own to be held to, and gets none.
    mutating func timings(in take: LessonTake, by verifier: LessonVerifier) -> [String: Double] {
        let wanted = Dictionary(take.targets.filter { !$0.grace }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var best: [String: Reading] = [:]
        for hit in take.played {
            for reading in readings(of: hit, among: wanted, in: take, by: verifier) where reading.isBetter(than: best[reading.note]) {
                best[reading.note] = reading
            }
        }
        return best.mapValues { $0.beats * 60 / take.tempo }
    }

    /// The keys are on another grid: at another tempo, or in another time through.
    mutating func forget() {
        known = [:]
    }

    private mutating func readings(
        of hit: LessonTake.Hit, among wanted: [String: LessonNote], in take: LessonTake, by verifier: LessonVerifier
    ) -> [Reading] {
        if let found = known[hit] { return found }
        guard let beat = hit.beat else { return [] }
        let alone = take.with(played: [hit])
        var wide = alone
        wide.window = take.window * Self.reach
        let read = { (lit: [String], counted: Bool) in
            lit.compactMap { wanted[$0] }.map { Reading(note: $0.id, beats: beat - $0.beat, counted: counted) }
        }
        let counted = read(verifier.verify(alone).green, true)
        let found = counted.isEmpty ? read(verifier.verify(wide).green, false) : counted
        known[hit] = found
        return found
    }
}

/// His timing on the notes of the time through he is on, and on those of the one before, which stays on the
/// page until he plays over it. Seconds from the beat by note, negative when early.
nonisolated struct SectionTiming: Equatable, Sendable {
    var now: [String: Double] = [:]
    var before: [String: Double] = [:]
}

/// How one time through went, in a few words: on the click, early or late and by how much, or loose. The
/// numbers are the typical distances a kept pass has (`ClickDistance`), over every note he struck a key for.
nonisolated struct TimingVerdict: Equatable, Sendable {
    /// Fewer notes than this say nothing about a time through.
    private static let fewest = 3
    private static let steadyShare = 0.25
    private static let leaningShare = 0.3

    let text: String
    let isOnTheClick: Bool

    init?(seconds: [Double], window: Double) {
        guard seconds.count >= Self.fewest, let lead = ClickDistance.median(seconds),
              let typical = ClickDistance.median(seconds.map(abs)) else { return nil }
        let ms = { (value: Double) in Int((abs(value) * 1000).rounded()) }
        isOnTheClick = typical <= Self.steadyShare * window
        if isOnTheClick {
            text = "on the click · ±\(ms(typical)) ms"
        } else if abs(lead) >= Self.leaningShare * window {
            text = "\(lead > 0 ? "late" : "early") · \(ms(lead)) ms"
        } else {
            text = "loose · ±\(ms(typical)) ms"
        }
    }
}
