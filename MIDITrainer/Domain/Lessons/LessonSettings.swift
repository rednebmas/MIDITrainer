import Foundation

/// What he has set up for lessons on this device.
nonisolated struct LessonSettings: Codable, Equatable, Sendable {
    /// The keyboard's click keys start above C7, which is silent on Sam's Nord.
    static let clickKeys = 97...108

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

    /// Which way a key moves the tempo: 1 for the faster key, -1 for the slower one, nil for a key that is a note.
    func tempoDirection(ofKey key: Int) -> Int? {
        key == fasterKey ? 1 : key == slowerKey ? -1 : nil
    }
}
