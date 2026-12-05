import Foundation

/// Sounds laid on the beats of a run, counted in the order they come: what `TrackPlayer` hands over on time.
nonisolated protocol TimedTrack: Sendable {
    associatedtype Sound: Sendable

    /// The sound at `index`, or nil where the track is silent.
    func sound(at index: Int) -> Sound?
    func time(of index: Int) -> TimeInterval
    /// Beats stay the same when the tempo changes, so they say where a track that replaces this one carries on.
    func beat(of index: Int) -> Double
    func beat(at time: TimeInterval) -> Double
    func first(fromBeat beat: Double) -> Int
}

nonisolated extension TimedTrack {
    func first(after time: TimeInterval) -> Int {
        first(fromBeat: beat(at: time))
    }
}
