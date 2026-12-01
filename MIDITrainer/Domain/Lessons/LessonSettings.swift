import Foundation

/// What a key of his keyboard does in a lesson when it is not a note.
nonisolated enum LessonKey: Equatable, Sendable {
    case faster, slower, play
}

/// What he has set up for lessons on this device.
nonisolated struct LessonSettings: Codable, Equatable, Sendable {
    /// The keyboard's click keys start above C7, which is silent on Sam's Nord.
    static let clickKeys = 97...108
    /// How many beats before the music reaches the next page the page can be set to turn.
    static let pageTurnLeads = 0...8
    private static let defaultPageTurnLead = 1
    /// How many clean passes in a row the chime can be set to mark. 0 marks none.
    static let streakGoals = 0...10
    private static let defaultStreakGoal = 3

    var metronome = MetronomeSettings()
    /// The key sent for the click on the One, and for every other click, when the click goes out over MIDI.
    var oneKey = 100
    var beatKey = 101
    /// Keys of his keyboard that make the section he is on faster or slower, and that start or stop it. One key does one job.
    var fasterKey: Int? { didSet { release(fasterKey, from: \.fasterKey) } }
    var slowerKey: Int? { didSet { release(slowerKey, from: \.slowerKey) } }
    var playKey: Int? { didSet { release(playKey, from: \.playKey) } }

    /// The page-turn lead he has chosen, or nil while he has not chosen one.
    var pageTurnBeats: Int?

    /// How many beats before the music reaches the next page the page turns, while a section plays to the click.
    var pageTurnLead: Int {
        get { pageTurnBeats ?? Self.defaultPageTurnLead }
        set { pageTurnBeats = newValue }
    }

    /// The streak he has chosen to have marked, or nil while he has not chosen one.
    var streakPasses: Int?

    /// How many clean passes in a row are marked with the chime and a toast, and again at every that many more.
    var streakGoal: Int {
        get { streakPasses ?? Self.defaultStreakGoal }
        set { streakPasses = newValue }
    }

    private static let keyJobs: [(WritableKeyPath<LessonSettings, Int?>, LessonKey)] = [
        (\.fasterKey, .faster), (\.slowerKey, .slower), (\.playKey, .play),
    ]

    /// What a key does, or nil for a key that is a note.
    func action(ofKey key: Int) -> LessonKey? {
        Self.keyJobs.first { self[keyPath: $0.0] == key }?.1
    }

    private mutating func release(_ key: Int?, from job: WritableKeyPath<LessonSettings, Int?>) {
        guard let key else { return }
        for (other, _) in Self.keyJobs where other != job && self[keyPath: other] == key {
            self[keyPath: other] = nil
        }
    }
}
