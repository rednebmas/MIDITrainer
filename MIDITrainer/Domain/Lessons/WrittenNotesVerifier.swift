import Foundation

/// He plays the notes written on the page. The definition is `piano/verifiers/written-notes.js` in the brain
/// repo: for the same take this must give the same result, which `WrittenNotesVerifierTests` holds it to.
nonisolated struct WrittenNotesVerifier: LessonVerifier {
    static let id = "written-notes"
    private static let graceLeadBeats = 0.5
    private static let lookAhead = 6

    func verify(_ take: LessonTake) -> LessonVerdict {
        let wanted = take.notes.filter(\.isTarget)
        var green = take.clickOn ? Self.matchInTime(take, wanted) : Self.matchInOrder(take, wanted)
        let hit = wanted.count { green.contains($0.id) }
        Self.carryTies(take.notes, &green)
        return LessonVerdict(
            green: green,
            share: wanted.isEmpty ? 0 : Double(hit) / Double(wanted.count),
            bars: Self.barResults(wanted, green)
        )
    }

    private static func isInTime(_ take: LessonTake, _ note: LessonNote, _ hit: LessonTake.Hit) -> Bool {
        guard hit.midi == note.midi, let beat = hit.beat else { return false }
        let seconds = (beat - note.beat) * 60 / take.tempo
        let early = note.grace ? graceLeadBeats * 60 / take.tempo : take.window
        return seconds >= -early && seconds <= take.window
    }

    private static func matchInTime(_ take: LessonTake, _ wanted: [LessonNote]) -> [String] {
        var used: Set<Int> = []
        return wanted.compactMap { note in
            let candidates = take.played.indices.filter { !used.contains($0) && isInTime(take, note, take.played[$0]) }
            guard let best = candidates.min(by: { distance(take, note, $0) < distance(take, note, $1) }) else { return nil }
            used.insert(best)
            return note.id
        }
    }

    private static func distance(_ take: LessonTake, _ note: LessonNote, _ index: Int) -> Double {
        abs((take.played[index].beat ?? 0) - note.beat)
    }

    private static func matchInOrder(_ take: LessonTake, _ wanted: [LessonNote]) -> [String] {
        var at = 0
        return wanted.compactMap { note in
            let reach = at..<min(take.played.count, at + lookAhead)
            guard let found = reach.first(where: { take.played[$0].midi == note.midi }) else { return nil }
            at = found + 1
            return note.id
        }
    }

    private static func carryTies(_ notes: [LessonNote], _ green: inout [String]) {
        for (index, note) in notes.enumerated() where note.tied {
            guard let from = notes[..<index].last(where: { $0.midi == note.midi && $0.staff == note.staff }) else { continue }
            if green.contains(from.id), !green.contains(note.id) { green.append(note.id) }
        }
    }

    private static func barResults(_ wanted: [LessonNote], _ green: [String]) -> [LessonVerdict.Bar] {
        var bars: [Int: Bool] = [:]
        for note in wanted {
            bars[note.bar] = (bars[note.bar] ?? true) && green.contains(note.id)
        }
        return bars.keys.sorted().map { LessonVerdict.Bar(number: $0, ok: bars[$0] ?? false) }
    }
}
