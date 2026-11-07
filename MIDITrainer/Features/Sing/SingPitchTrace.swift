import Foundation

/// Frames for the scrolling line, read by the graph on every display frame. Deliberately
/// not observable, so 100 readings a second can't invalidate SwiftUI views.
final class SingPitchTrace {
    private static let keptSeconds = 8.0

    private(set) var frames: [PitchFrame] = []
    /// The MIDI notes sounding at each frame's time, for drawing beside the voice.
    private(set) var keys: [KeyFrame] = []
    /// Wall-clock instant of tracker time zero. Fixed per note so the whole line moves rigidly.
    private(set) var anchor: Date?

    func append(_ newFrames: [PitchFrame], keys sounding: Set<Int> = [], at now: Date) {
        guard let last = newFrames.last else { return }
        if anchor == nil { anchor = now.addingTimeInterval(-last.time) }
        frames.append(contentsOf: newFrames)
        frames.removeAll { $0.time < last.time - Self.keptSeconds }
        keys.append(contentsOf: newFrames.map { KeyFrame(time: $0.time, notes: sounding) })
        keys.removeAll { $0.time < last.time - Self.keptSeconds }
    }

    func reset() {
        frames = []
        keys = []
        anchor = nil
    }
}

nonisolated struct KeyFrame: Equatable {
    let time: TimeInterval
    let notes: Set<Int>
}
