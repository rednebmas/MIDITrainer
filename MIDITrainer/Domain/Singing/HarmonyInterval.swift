import Foundation

/// The common harmony intervals the Harmony drill asks for, by size in semitones.
nonisolated enum HarmonyInterval: Int, CaseIterable, Identifiable, Sendable {
    case minorThird = 3
    case majorThird = 4
    case perfectFourth = 5
    case perfectFifth = 7
    case minorSixth = 8
    case majorSixth = 9
    case octave = 12

    var id: Int { rawValue }
    var semitones: Int { rawValue }
    var shortLabel: String { IntervalName.label(semitones: rawValue) }

    var name: String {
        switch self {
        case .minorThird: return "minor 3rd"
        case .majorThird: return "major 3rd"
        case .perfectFourth: return "perfect 4th"
        case .perfectFifth: return "perfect 5th"
        case .minorSixth: return "minor 6th"
        case .majorSixth: return "major 6th"
        case .octave: return "octave"
        }
    }
}

nonisolated enum HarmonyDirection: String, CaseIterable, Identifiable, Sendable {
    case above
    case below
    case both

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .above: return "Above"
        case .below: return "Below"
        case .both: return "Above or below"
        }
    }
}

/// The Interval menu: a random common interval each note, or one interval to drill.
nonisolated enum HarmonyIntervalChoice: Hashable, Identifiable, Sendable {
    case randomCommon
    case only(HarmonyInterval)

    static let allCases: [HarmonyIntervalChoice] = [.randomCommon] + HarmonyInterval.allCases.map { .only($0) }

    var id: Int {
        guard case .only(let interval) = self else { return 0 }
        return interval.rawValue
    }

    var displayName: String {
        guard case .only(let interval) = self else { return "Random (common)" }
        return interval.name.prefix(1).uppercased() + interval.name.dropFirst()
    }

    var intervals: [HarmonyInterval] {
        guard case .only(let interval) = self else { return HarmonyInterval.allCases }
        return [interval]
    }
}

nonisolated struct HarmonyOptions: Equatable, Sendable {
    var interval: HarmonyIntervalChoice = .randomCommon
    var direction: HarmonyDirection = .above
}
