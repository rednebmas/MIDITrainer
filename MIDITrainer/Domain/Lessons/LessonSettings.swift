import Foundation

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
    /// Keys of his keyboard that make the section he is on faster or slower. One key cannot do both.
    var fasterKey: Int? {
        didSet { if fasterKey != nil, fasterKey == slowerKey { slowerKey = nil } }
    }
    var slowerKey: Int? {
        didSet { if slowerKey != nil, slowerKey == fasterKey { fasterKey = nil } }
    }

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

    /// Which way a key moves the tempo: 1 for the faster key, -1 for the slower one, nil for a key that is a note.
    func tempoDirection(ofKey key: Int) -> Int? {
        key == fasterKey ? 1 : key == slowerKey ? -1 : nil
    }
}
