#if DEBUG
import Foundation

/// The keys a demo launch asks for in place of a section's written notes, for a section whose verifier takes
/// other keys than the page shows: `LESSON_DEMO_STRIKES=0:40,1:68,4.5:35` strikes key 40 on section beat 0,
/// 68 on beat 1 and 35 on beat 4.5, every time through. Commas, spaces and new lines all separate them, so a
/// list written by hand can be given as it stands.
nonisolated struct LessonDemoStrikes {
    private struct Strike {
        let beat: Double
        let key: Int
    }

    private let strikes: [Strike]

    init?(_ environment: [String: String]) {
        let asked = (environment["LESSON_DEMO_STRIKES"] ?? "").split { $0 == "," || $0.isWhitespace }.compactMap(Self.strike)
        strikes = asked.enumerated().sorted { ($0.element.beat, $0.offset) < ($1.element.beat, $1.offset) }.map(\.element)
        if strikes.isEmpty { return nil }
    }

    /// The strikes that fall in `bars`, as notes of his to strike, in the order of their beats.
    func notes(in bars: [LessonBar]) -> [LessonNote] {
        strikes.enumerated().compactMap { index, strike in
            guard let bar = bars.first(where: { $0.beat <= strike.beat && strike.beat < $0.endBeat }) else { return nil }
            return LessonNote(
                id: "demo-\(index)", midi: strike.key, bar: bar.number, beat: strike.beat, beats: 0, grace: false,
                tied: false, staff: 0, played: true, page: bar.page, rect: bar.rect
            )
        }
    }

    private static func strike(_ pair: Substring) -> Strike? {
        let parts = pair.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let beat = Double(parts[0]), let key = Int(parts[1]), (0...127).contains(key) else { return nil }
        return Strike(beat: beat, key: key)
    }
}
#endif
