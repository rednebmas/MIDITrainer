import Foundation

nonisolated struct SungNoteGrade: Equatable {
    static let entrySeconds = 0.25
    static let zoneCents = 25.0
    private static let minSettledFrames = 30

    let centerCents: Double
    let zoneShare: Double
    let wobbleCents: Double?

    /// Grades the note settled on: the slide in is skipped and any octave counts.
    /// `frames` must start at the voice's onset. Nil when too little was sung to judge.
    init?(frames: [PitchFrame], targetMidi: Int) {
        guard let onset = frames.first(where: { $0.midi != nil })?.time else { return nil }
        let settled = frames.filter { $0.time >= onset + Self.entrySeconds }
        let gaps = settled.compactMap(\.midi).map {
            PitchMath.wrappedSemitones($0, from: Double(targetMidi)) * 100
        }
        guard gaps.count >= Self.minSettledFrames else { return nil }
        centerCents = PitchMath.median(gaps)
        zoneShare = Double(gaps.filter { abs($0) <= Self.zoneCents }.count) / Double(gaps.count)
        let longest = WobbleMeter.heldStretches(settled.map(\.midi)).max { $0.count < $1.count }
        wobbleCents = longest.map { WobbleMeter.measure($0).widthCents }
    }
}
