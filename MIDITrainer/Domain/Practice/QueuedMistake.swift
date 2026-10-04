import Foundation

/// Represents a sequence that was answered incorrectly and is queued for re-asking.
///
/// Ladder semantics: `currentClearance` is the gap (in questions) before the
/// next re-ask. It starts at the base clearance setting and grows by one
/// clearance unit per successful re-ask; a failure steps it back one unit
/// (floor at base). Mistakes never clear — the ladder climbs indefinitely.
struct QueuedMistake: Equatable, Codable {
    /// Shared initial spacing for new mistakes (kept in one place to avoid drift between runtime and persistence).
    static let initialClearanceDistance = 3

    /// Unique identifier for this queued entry (database row ID).
    let id: Int64

    /// The seed used to regenerate the exact same sequence.
    let seed: UInt64

    /// The settings snapshot used to generate the sequence (captured at queue time).
    let settings: PracticeSettingsSnapshot

    /// Human-readable name of the melody source (e.g., "Art Pepper - Anthropology").
    let sourceName: String?

    /// Questions to wait between re-asks; one rung of the ladder per clearance unit.
    var currentClearance: Int

    /// The clearance setting `currentClearance` is denominated in, recorded on
    /// every ladder step so a rung stays interpretable after the setting changes.
    /// Nil for rows written before the unit was persisted.
    var clearanceUnit: Int?

    /// Exact number of failures for this queued mistake (the initial failure counts as 1).
    var totalFailures: Int?

    /// Questions answered since this was queued or since its last re-ask.
    var questionsWaited: Int

    /// Whether this mistake is due to be re-asked (has waited enough questions).
    var isDue: Bool {
        questionsWaited >= currentClearance
    }

    /// The timestamp when this mistake was first queued.
    let queuedAt: Date

    /// Creates a new queued mistake with default initial values.
    init(id: Int64, seed: UInt64, settings: PracticeSettingsSnapshot, sourceName: String? = nil, queuedAt: Date = Date()) {
        self.id = id
        self.seed = seed
        self.settings = settings
        self.sourceName = sourceName
        self.currentClearance = Self.initialClearanceDistance
        self.clearanceUnit = Self.initialClearanceDistance
        self.totalFailures = 1
        self.questionsWaited = 0
        self.queuedAt = queuedAt
    }

    /// Creates a queued mistake with all values specified (for loading from persistence).
    init(
        id: Int64,
        seed: UInt64,
        settings: PracticeSettingsSnapshot,
        sourceName: String?,
        currentClearance: Int,
        clearanceUnit: Int? = nil,
        totalFailures: Int?,
        questionsWaited: Int,
        queuedAt: Date
    ) {
        self.id = id
        self.seed = seed
        self.settings = settings
        self.sourceName = sourceName
        self.currentClearance = currentClearance
        self.clearanceUnit = clearanceUnit
        self.totalFailures = totalFailures.map { max(1, $0) }
        self.questionsWaited = questionsWaited
        self.queuedAt = queuedAt
    }
}
