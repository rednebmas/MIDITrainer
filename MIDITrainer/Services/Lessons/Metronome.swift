import Foundation

/// Where a click sounds.
typealias ClickSink = any TrackSink<MetronomeClick>

/// Plays a click track on time.
typealias Metronome = TrackPlayer<ClickTrack>
