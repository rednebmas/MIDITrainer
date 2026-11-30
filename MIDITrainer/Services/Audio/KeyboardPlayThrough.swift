import Combine
import Foundation

/// Sounds what is played on the MIDI keyboard through the app's piano: a key sounds until it is lifted,
/// or until the sustain pedal comes up. Works wherever the app is running, the background included.
final class KeyboardPlayThrough {
    typealias Voice = PianoSamplePlayer.Voice

    var isEnabled = false {
        didSet { if !isEnabled { silence() } }
    }

    private let strike: (UInt8, UInt8) -> Voice?
    private let damp: (Voice) -> Void
    private var held: [UInt8: Voice] = [:]
    private var sustained: [Voice] = []
    private var pedalIsDown = false
    private var subscriptions: Set<AnyCancellable> = []

    init(strike: @escaping (UInt8, UInt8) -> Voice?, damp: @escaping (Voice) -> Void) {
        self.strike = strike
        self.damp = damp
    }

    convenience init(keyboard: CoreMIDIAdapter, settings: SettingsStore, piano: PianoSamplePlayer = .shared) {
        self.init(strike: { piano.play(midiNote: $0, velocity: $1) }, damp: piano.release)
        keyboard.playedNotes.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.play($0) }
            .store(in: &subscriptions)
        keyboard.sustainEvents.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.pedal(isDown: $0) }
            .store(in: &subscriptions)
        settings.$keyboardPlayThrough
            .sink { [weak self] in self?.isEnabled = $0 }
            .store(in: &subscriptions)
    }

    func play(_ event: MIDINoteEvent) {
        switch event {
        case .noteOn(let note, let velocity):
            lift(note)
            if isEnabled { held[note] = strike(note, velocity) }
        case .noteOff(let note):
            lift(note)
        }
    }

    func pedal(isDown: Bool) {
        pedalIsDown = isDown
        if !isDown { dampSustained() }
    }

    private func lift(_ note: UInt8) {
        guard let voice = held.removeValue(forKey: note) else { return }
        if pedalIsDown {
            sustained.append(voice)
        } else {
            damp(voice)
        }
    }

    private func dampSustained() {
        sustained.forEach(damp)
        sustained = []
    }

    private func silence() {
        held.values.forEach(damp)
        held = [:]
        dampSustained()
    }
}
