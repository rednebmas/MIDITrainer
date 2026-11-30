import Foundation

/// What he has set up for lessons on this device.
nonisolated struct LessonSettings: Codable, Equatable, Sendable {
    /// The keyboard's click keys start above C7, which is silent on Sam's Nord.
    static let clickKeys = 97...108

    var metronome = MetronomeSettings()
    /// The key sent for the click on the One, and for every other click, when the click goes out over MIDI.
    var oneKey = 100
    var beatKey = 101
}
