import Foundation

/// The click as notes sent to the keyboard, where Sam's Nord has a click sound on each key above C7.
nonisolated final class MIDIClickSink: TrackSink, @unchecked Sendable {
    private static let noteLength = 0.06
    private static let offbeatLevel = 0.6

    let lead = KeyboardNotes.bluetoothDelay
    private let notes: KeyboardNotes
    private let oneKey: UInt8
    private let beatKey: UInt8

    init(midiService: MIDIService, settings: LessonSettings, channel: Int, volume: Double) {
        notes = KeyboardNotes(midiService: midiService, channel: channel, volume: volume)
        oneKey = UInt8(clamping: settings.oneKey)
        beatKey = UInt8(clamping: settings.beatKey)
    }

    func play(_ click: MetronomeClick) {
        let level = click.level * (click.kind == .offbeat ? Self.offbeatLevel : 1)
        notes.strike(click.kind == .one ? oneKey : beatKey, level: level, for: Self.noteLength)
    }

    func silence() {
        notes.silence()
    }
}
