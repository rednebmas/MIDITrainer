import Foundation

nonisolated enum KeyboardEvent: Equatable, Sendable {
    case noteOn(Int)
    case noteOff(Int)
    case sustain(isDown: Bool)
}

/// What a MIDI keyboard is sounding, on the mic's frame clock. Grading is suspended while
/// any note sounds (pressed, or released under the sustain pedal) and for a short tail after,
/// so the keys' own sound reaching the mic is never graded as the voice.
nonisolated struct KeyboardActivity: Equatable {
    /// A released piano note is damped within about 0.1–0.2 s, and the mic pipeline adds about
    /// 60 ms (a 21 ms tap buffer plus the 37 ms analysis window). 0.3 s covers both.
    static let releaseTailSeconds = 0.3

    private(set) var pressed: Set<Int> = []
    private(set) var sustained: Set<Int> = []
    private(set) var pedalDown = false
    private var silentSince: TimeInterval?

    var soundingNotes: Set<Int> { pressed.union(sustained) }

    mutating func apply(_ event: KeyboardEvent, at time: TimeInterval) {
        switch event {
        case .noteOn(let note):
            pressed.insert(note)
            sustained.remove(note)
        case .noteOff(let note):
            pressed.remove(note)
            if pedalDown { sustained.insert(note) }
        case .sustain(let isDown):
            pedalDown = isDown
            if !isDown { sustained = [] }
        }
        silentSince = soundingNotes.isEmpty && !pedalDown ? (silentSince ?? time) : nil
    }

    func suspendsGrading(at time: TimeInterval) -> Bool {
        if !soundingNotes.isEmpty || pedalDown { return true }
        guard let silentSince else { return false }
        return time < silentSince + Self.releaseTailSeconds
    }
}
