import Foundation

nonisolated struct SungNoteGrade: Equatable {
    static let entrySeconds = 0.25
    static let zoneCents = 25.0
    private static let minSettledFrames = 30

    let centerCents: Double
    let zoneShare: Double
    let wobbleCents: Double?

    /// Grades a whole attempt: the slide in is skipped and any octave counts.
    /// `frames` must start at the voice's onset. Nil when too little was sung to judge.
    init?(frames: [PitchFrame], targetMidi: Int) {
        guard let onset = frames.first(where: { $0.midi != nil })?.time else { return nil }
        self.init(window: frames.filter { $0.time >= onset + Self.entrySeconds }, targetMidi: targetMidi)
    }

    /// Grades exactly the frames given, such as the window a note was held for.
    init?(window: [PitchFrame], targetMidi: Int) {
        let gaps = window.compactMap(\.midi).map {
            PitchMath.wrappedSemitones($0, from: Double(targetMidi)) * 100
        }
        guard gaps.count >= Self.minSettledFrames else { return nil }
        centerCents = PitchMath.median(gaps)
        zoneShare = Double(gaps.filter { abs($0) <= Self.zoneCents }.count) / Double(gaps.count)
        let longest = WobbleMeter.heldStretches(window.map(\.midi)).max { $0.count < $1.count }
        wobbleCents = longest.map { WobbleMeter.measure($0).widthCents }
    }
}
