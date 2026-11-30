import Combine
import Foundation

/// A key going down, with when it was struck on `HostClock`.
nonisolated struct TimedNote: Equatable, Sendable {
    let note: UInt8
    let velocity: UInt8
    let time: TimeInterval
}

/// A keyboard that says when each key was struck, for features that judge timing.
protocol TimedNoteSource: AnyObject {
    var timedNotes: AnyPublisher<TimedNote, Never> { get }
}
