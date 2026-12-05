import Foundation

/// Keys the keyboard strikes together for him, and how long each sounds.
nonisolated struct KeyboardStrike: Equatable, Sendable {
    struct Key: Equatable, Sendable {
        let midi: UInt8
        let seconds: TimeInterval
    }

    let time: TimeInterval
    let keys: [Key]
}

/// Every note of one run that the keyboard plays for him to hear: the written notes that are his to strike,
/// where they are written on the grid, time through after time through.
/// The places of the track begin a time through before the first, in which nothing sounds but a grace note
/// that leads into the first One, so the count-in is otherwise the click's alone.
nonisolated struct PlayAlongTrack: TimedTrack, Equatable {
    /// A note is let go this many beats before its written end, or a quarter of its length where that is
    /// less, so the same key can be struck again.
    private static let releaseBeats = 0.1
    private static let nearEnough = 1e-9

    private struct Key: Equatable, Sendable {
        let midi: UInt8
        /// Beats from the loop's first beat. Just under a whole time through for a note that leads into it.
        let beat: Double
        let beats: Double
        let leadsIn: Bool
    }

    private(set) var loop: LessonLoop
    /// The keys struck together, in the order they come in a time through.
    private let chords: [[Key]]

    /// Nil when none of `notes` is his to strike.
    init?(notes: [LessonNote], on loop: LessonLoop) {
        let keys = notes.filter(\.isTarget).map { Self.key(for: $0, among: notes, on: loop) }
        guard !keys.isEmpty else { return nil }
        self.loop = loop
        chords = Dictionary(grouping: keys, by: \.beat).values.map(Self.chord).sorted { $0[0].beat < $1[0].beat }
    }

    /// The same notes on another grid: at another tempo, or begun again somewhere else.
    func on(_ loop: LessonLoop) -> PlayAlongTrack {
        var track = self
        track.loop = loop
        return track
    }

    /// Every key the track ever strikes.
    var keys: Set<UInt8> { Set(chords.joined().map(\.midi)) }

    func sound(at index: Int) -> KeyboardStrike? {
        let struck = chords[place(of: index)].filter { timeThrough(of: index) >= 0 || $0.leadsIn }
        guard !struck.isEmpty else { return nil }
        let keys = struck.map { KeyboardStrike.Key(midi: $0.midi, seconds: $0.beats * loop.secondsPerBeat) }
        return KeyboardStrike(time: time(of: index), keys: keys)
    }

    func time(of index: Int) -> TimeInterval {
        loop.time(ofLoopBeat: beat(of: index))
    }

    /// Beats are counted from the first One.
    func beat(of index: Int) -> Double {
        Double(timeThrough(of: index)) * loop.length + chords[place(of: index)][0].beat
    }

    func beat(at time: TimeInterval) -> Double {
        loop.loopBeat(at: time)
    }

    func first(fromBeat beat: Double) -> Int {
        let timeThrough = (beat / loop.length).rounded(.down)
        let within = beat - timeThrough * loop.length - Self.nearEnough
        let place = chords.firstIndex { $0[0].beat >= within } ?? chords.count
        return max((Int(timeThrough) + 1) * chords.count + place, 0)
    }

    /// Which time through `index` falls in, from 0. The places before it are the count-in's.
    private func timeThrough(of index: Int) -> Int {
        index / chords.count - 1
    }

    private func place(of index: Int) -> Int {
        index % chords.count
    }

    /// One key for each pitch, the lowest first: a note written in both hands is struck once, for the longer.
    private static func chord(_ keys: [Key]) -> [Key] {
        Dictionary(keys.map { ($0.midi, $0) }) { $0.beats >= $1.beats ? $0 : $1 }.values.sorted { $0.midi < $1.midi }
    }

    private static func key(for note: LessonNote, among notes: [LessonNote], on loop: LessonLoop) -> Key {
        let held = note.grace ? LessonNote.graceLeadBeats : notes.beatsHeld(from: note)
        let beat = note.strikeBeat - loop.firstBeat
        return Key(
            midi: UInt8(clamping: note.midi), beat: beat < 0 ? beat + loop.length : beat,
            beats: held - min(releaseBeats, held / 4), leadsIn: beat < 0
        )
    }
}

nonisolated extension PlayAlongTrack: CustomStringConvertible {
    var description: String {
        "\(chords.count) strikes a time through of \(loop.length) beats at ♩\(loop.tempo), the first One at \(loop.firstOne)"
    }
}

nonisolated extension Array where Element == LessonNote {
    /// How long a struck note is held: its own length, and that of every note tied on to it.
    func beatsHeld(from note: LessonNote) -> Double {
        let ties = filter { $0.tied && $0.midi == note.midi && $0.staff == note.staff && $0.beats > 0 }
        var end = note.beat + note.beats
        while let tied = ties.first(where: { abs($0.beat - end) < 1e-6 }) {
            end = tied.beat + tied.beats
        }
        return end - note.beat
    }
}
