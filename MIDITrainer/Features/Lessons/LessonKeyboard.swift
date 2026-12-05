import Combine
import Foundation

/// The keyboard playing a run's written notes over MIDI, for him to hear and play along with. It keeps time
/// on a queue of its own, as the click does, and plays on the channel and at the volume Practice plays its
/// melodies on.
final class LessonKeyboard: SectionKeyboard {
    private let engine = TrackPlayer<PlayAlongTrack>()
    private let midiService: MIDIService
    private let settingsStore: SettingsStore
    private let owner: String
    private var playing: (track: PlayAlongTrack, notes: KeyboardNotes)?
    private var output: AnyCancellable?

    init(midiService: MIDIService, settingsStore: SettingsStore, owner: String = "lesson page") {
        self.midiService = midiService
        self.settingsStore = settingsStore
        self.owner = owner
        output = midiService.selectedOutputPublisher.map { $0?.name }.removeDuplicates().dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.outputChanged(to: $0) }
    }

    func play(_ notes: [LessonNote], on loop: LessonLoop) {
        guard let track = PlayAlongTrack(notes: notes, on: loop) else { return stop() }
        let keys = KeyboardNotes(
            midiService: midiService, channel: settingsStore.melodyMIDIChannel, volume: settingsStore.midiOutputVolume
        )
        playing = (track, keys)
        AudioLog.shared.note("keyboard playing along started for \(owner): \(track)")
        engine.start(track, through: keys)
    }

    func retime(_ loop: LessonLoop) {
        guard let playing else { return }
        let track = playing.track.on(loop)
        self.playing = (track, playing.notes)
        AudioLog.shared.note("keyboard playing along changed for \(owner): \(track)")
        engine.start(track, through: playing.notes, keepingTime: true)
    }

    func stop() {
        guard playing != nil else { return }
        AudioLog.shared.note("keyboard playing along stopped for \(owner)")
        playing = nil
        engine.stop()
    }

    /// A keyboard that has gone out of reach cannot be told to let go of a key, so it is told when it goes
    /// and again when it is back: every key of the run, whether or not it is known to sound.
    private func outputChanged(to name: String?) {
        guard let playing else { return }
        AudioLog.shared.note("keyboard playing along for \(owner): the keyboard is now \(name ?? "out of reach")")
        playing.notes.release(playing.track.keys)
    }
}
