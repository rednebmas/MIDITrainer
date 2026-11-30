import Foundation

/// How many beats are covered while he plays a section that has him read ahead. The lesson says where the
/// number starts (`hide`), and he raises it himself, a beat at a time, as far as two full bars.
nonisolated extension LessonSection {
    /// Whether he reads ahead here: the lesson says how many beats to cover and where each beat is.
    var readsAhead: Bool { hide != nil && columns?.isEmpty == false }

    /// The most beats that can be covered: two full bars.
    var mostCovered: Int { Int((2 * beatsPerBar).rounded()) }

    /// `beats` kept between nothing covered and two full bars.
    func coverable(_ beats: Int) -> Int {
        min(max(beats, 0), mostCovered)
    }
}

nonisolated enum CoveredBeats {
    /// What follows the number: "beat covered" for one, "beats covered" otherwise.
    static func caption(_ count: Int) -> String {
        count == 1 ? "beat covered" : "beats covered"
    }

    /// "2 beats covered", or nil when nothing is covered.
    static func label(_ count: Int?) -> String? {
        guard let count, count > 0 else { return nil }
        return "\(count) \(caption(count))"
    }
}
