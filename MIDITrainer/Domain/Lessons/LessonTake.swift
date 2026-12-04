import Foundation

/// What a verifier is handed for one pass, exactly as `lesson-bundle.md` describes it.
nonisolated struct LessonTake: Encodable, Equatable, Sendable {
    struct Hit: Encodable, Equatable, Sendable {
        let midi: Int
        /// Counted from the pass's first One; nil when the click is off.
        let beat: Double?

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(midi, forKey: .midi)
            try container.encode(beat, forKey: .beat)
        }

        private enum CodingKeys: String, CodingKey {
            case midi, beat
        }
    }

    var tempo: Double
    var clickOn: Bool
    var window: Double
    var beatsPerBar: Double
    var params: JSONValue
    var notes: [LessonNote]
    var bars: [LessonBar]
    var played: [Hit]
}

/// What counted in one pass.
nonisolated struct LessonVerdict: Decodable, Equatable, Sendable {
    struct Bar: Decodable, Equatable, Sendable {
        let number: Int
        let ok: Bool
    }

    static let nothing = LessonVerdict(green: [], share: 0, bars: [])

    let green: [String]
    let share: Double
    let bars: [Bar]

    var missedBars: [Int] {
        bars.filter { !$0.ok }.map(\.number)
    }
}

nonisolated extension LessonVerdict {
    /// What counted among `wanted`, the notes asked of him: the share of them that are green, and each of
    /// their bars, which is right when every one of its notes is.
    init(green: [String], of wanted: [LessonNote]) {
        let lit = Set(green)
        var bars: [Int: Bool] = [:]
        for note in wanted {
            bars[note.bar] = (bars[note.bar] ?? true) && lit.contains(note.id)
        }
        self.init(
            green: green,
            share: wanted.isEmpty ? 0 : Double(wanted.count { lit.contains($0.id) }) / Double(wanted.count),
            bars: bars.keys.sorted().map { Bar(number: $0, ok: bars[$0] ?? false) }
        )
    }
}

nonisolated protocol LessonVerifier {
    func verify(_ take: LessonTake) -> LessonVerdict
}
