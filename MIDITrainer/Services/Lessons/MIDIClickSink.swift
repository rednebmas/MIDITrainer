import Foundation

/// The click as notes sent to the keyboard, where Sam's Nord has a click sound on each key above C7.
nonisolated final class MIDIClickSink: ClickSink, @unchecked Sendable {
    /// A Bluetooth keyboard sounds a note some milliseconds after it is sent, so the click leaves early.
    static let bluetoothDelay = 0.008
    private static let noteLength = 0.06
    private static let offbeatLevel = 0.6

    let lead = MIDIClickSink.bluetoothDelay
    private let midiService: MIDIService
    private let oneKey: UInt8
    private let beatKey: UInt8
    private let channel: Int
    private let volume: Double
    private let queue = DispatchQueue(label: "com.sambender.miditrainer.click-release")

    init(midiService: MIDIService, settings: LessonSettings, channel: Int, volume: Double) {
        self.midiService = midiService
        oneKey = UInt8(clamping: settings.oneKey)
        beatKey = UInt8(clamping: settings.beatKey)
        self.channel = channel
        self.volume = volume
    }

    func play(_ click: MetronomeClick) {
        let key = click.kind == .one ? oneKey : beatKey
        let level = click.level * (click.kind == .offbeat ? Self.offbeatLevel : 1)
        let velocity = UInt8(min(max((volume * level * 127).rounded(), 1), 127))
        midiService.send(noteOn: key, velocity: velocity, channel: channel)
        queue.asyncAfter(deadline: .now() + Self.noteLength) { [midiService, channel] in
            midiService.send(noteOff: key, channel: channel)
        }
    }

    func silence() {
        for key in Set([oneKey, beatKey]) {
            midiService.send(noteOff: key, channel: channel)
        }
    }
}
