import Foundation

/// The hands he played a time through with, worked out from the keys he struck, since he does not want to tell
/// the app which hand he is playing. Each key goes to the staff whose written notes it is nearest, and a hand is
/// in when its share of the keys is a third or more of its share of the written notes: a stray note or two does
/// not bring a hand in. The rule is `piano/scripts/hands.py` in the brain repo, measured on his recordings.
nonisolated struct HandsPlayed: Equatable, Sendable {
    private static let inShare = 1.0 / 3

    let staves: Set<Int>

    init(staves: Set<Int>) {
        self.staves = staves
    }

    /// Nil when no key he struck can be placed, which is no try at all.
    init?(_ take: LessonTake) {
        let written = Dictionary(grouping: take.targets, by: \.staff).mapValues { $0.map(\.midi) }
        let struck = take.played.compactMap { Self.staff(nearest: $0.midi, in: written) }
        guard !struck.isEmpty else { return nil }
        let keys = Dictionary(grouping: struck, by: { $0 }).mapValues { Double($0.count) / Double(struck.count) }
        let notes = Double(take.targets.count)
        staves = Set(written.filter { (keys[$0.key] ?? 0) >= Self.inShare * Double($0.value.count) / notes }.keys)
    }

    /// The time through asked only for the notes of these hands. One hand alone falls short of a page for two
    /// at any tempo, so the notes of a hand he left out say nothing about how he played.
    func verdict(of pass: JudgedPass) -> LessonVerdict {
        LessonVerdict(green: pass.verdict.green, of: pass.take.targets.filter { staves.contains($0.staff) })
    }

    /// The staff with a written note nearest the key. Nil when two staves are as near.
    private static func staff(nearest midi: Int, in written: [Int: [Int]]) -> Int? {
        let reach = written.compactMap { staff, notes in notes.map { abs($0 - midi) }.min().map { (far: $0, staff: staff) } }
            .sorted { $0.far < $1.far }
        guard let nearest = reach.first else { return nil }
        return reach.count > 1 && reach[1].far == nearest.far ? nil : nearest.staff
    }
}
