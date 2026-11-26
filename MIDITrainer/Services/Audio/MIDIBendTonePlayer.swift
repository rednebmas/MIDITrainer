import Foundation

/// Plays each tone as the nearest key plus pitch bend, on the Practice melody channel.
/// One channel: a new tone first releases the last one, then re-bends.
final class MIDIBendTonePlayer: TunervalTonePlayer {
    private let midiService: MIDIService
    private let settingsStore: SettingsStore
    private let sleep: (TimeInterval) async -> Void
    private var sounding: (note: UInt8, channel: Int)?
    private var releaseTask: Task<Void, Never>?

    init(
        midiService: MIDIService, settingsStore: SettingsStore,
        sleep: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) {
        self.midiService = midiService
        self.settingsStore = settingsStore
        self.sleep = sleep
    }

    func play(_ tone: TunervalTone) {
        release()
        let channel = settingsStore.melodyMIDIChannel
        let split = PitchBend.split(pitch: tone.pitch, rangeSemitones: settingsStore.tunerval.pitchBendRange)
        midiService.send(pitchBend: split.bend, channel: channel)
        midiService.send(noteOn: split.note, velocity: velocity(for: tone), channel: channel)
        sounding = (split.note, channel)
        releaseTask = Task { [weak self, sleep] in
            await sleep(tone.seconds)
            guard !Task.isCancelled else { return }
            self?.release()
        }
    }

    func silence() {
        release()
        midiService.send(pitchBend: PitchBend.center, channel: settingsStore.melodyMIDIChannel)
    }

    private func release() {
        releaseTask?.cancel()
        releaseTask = nil
        guard let sounding else { return }
        midiService.send(noteOff: sounding.note, channel: sounding.channel)
        self.sounding = nil
    }

    private func velocity(for tone: TunervalTone) -> UInt8 {
        UInt8(min(max((settingsStore.midiOutputVolume * tone.loudness * 127).rounded(), 1), 127))
    }
}
