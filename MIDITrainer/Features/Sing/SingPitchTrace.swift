import Foundation

/// Frames for the scrolling line, read by the graph on every display frame. Deliberately
/// not observable, so 100 readings a second can't invalidate SwiftUI views.
final class SingPitchTrace {
    private static let keptSeconds = 8.0

    private(set) var frames: [PitchFrame] = []
    /// Wall-clock instant of tracker time zero. Fixed per note so the whole line moves rigidly.
    private(set) var anchor: Date?

    func append(_ newFrames: [PitchFrame], at now: Date) {
        guard let last = newFrames.last else { return }
        if anchor == nil { anchor = now.addingTimeInterval(-last.time) }
        frames.append(contentsOf: newFrames)
        frames.removeAll { $0.time < last.time - Self.keptSeconds }
    }

    func reset() {
        frames = []
        anchor = nil
    }
}
