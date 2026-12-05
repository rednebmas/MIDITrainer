import Foundation

/// Keys the app strikes on the keyboard over MIDI. Each is let go when its time is up, and all of them at
/// once when the sound has to stop, so none is left sounding there.
nonisolated final class KeyboardNotes: TrackSink, @unchecked Sendable {
    /// A Bluetooth keyboard sounds a note some milliseconds after it is sent, so a note leaves early.
    static let bluetoothDelay = 0.008

    let lead = KeyboardNotes.bluetoothDelay
    private let midiService: MIDIService
    private let channel: Int
    private let volume: Double
    private let queue = DispatchQueue(label: "com.sambender.miditrainer.keyboard-notes")
    /// The keys that sound, each with the timer that lets it go.
    private var sounding: [UInt8: DispatchSourceTimer] = [:]

    init(midiService: MIDIService, channel: Int, volume: Double) {
        self.midiService = midiService
        self.channel = channel
        self.volume = volume
    }

    func play(_ strike: KeyboardStrike) {
        for key in strike.keys {
            self.strike(key.midi, for: key.seconds)
        }
    }

    /// A key that still sounds is let go first, and then sounds for the length of this strike.
    func strike(_ key: UInt8, level: Double = 1, for seconds: TimeInterval) {
        let velocity = UInt8(min(max((volume * level * 127).rounded(), 1), 127))
        queue.sync {
            if sounding[key] != nil { letGo([key]) }
            midiService.send(noteOn: key, velocity: velocity, channel: channel)
            sounding[key] = queue.strictTimer(after: seconds) { [self] in letGo([key]) }
        }
    }

    func silence() {
        queue.sync { letGo(Array(sounding.keys)) }
    }

    /// Lets go of `keys` whether or not they are known to sound: a keyboard that was out of reach when a
    /// key was let go may be sounding it still.
    func release(_ keys: some Sequence<UInt8>) {
        queue.sync { letGo(keys.sorted()) }
    }

    private func letGo(_ keys: [UInt8]) {
        for key in keys {
            sounding.removeValue(forKey: key)?.cancel()
            midiService.send(noteOff: key, channel: channel)
        }
    }
}
