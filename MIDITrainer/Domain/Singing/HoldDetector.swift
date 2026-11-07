import Foundation

/// Tracks how long the sung pitch has stayed in the ±25-cent zone. A rolling median over
/// 0.25 s smooths it first, so a ~5 Hz vibrato around an in-zone center doesn't break the hold.
nonisolated struct HoldDetector {
    static let smoothingSeconds = 0.25
    private static let minVoicedFrames = 13
    private static let maxFrameGap = 0.05

    let targetMidi: Int
    let holdSeconds: TimeInterval
    private(set) var smoothedCents: Double?
    private(set) var heldSeconds: TimeInterval = 0
    /// Start of the current unbroken hold, nil while out of the zone.
    private(set) var heldSince: TimeInterval?
    private var window: [PitchFrame] = []

    init(targetMidi: Int, holdSeconds: TimeInterval) {
        self.targetMidi = targetMidi
        self.holdSeconds = holdSeconds
    }

    var progress: Double { min(heldSeconds / holdSeconds, 1) }
    var isComplete: Bool { heldSeconds >= holdSeconds }

    mutating func append(_ frame: PitchFrame) {
        if let last = window.last, frame.time - last.time > Self.maxFrameGap { window = [] }
        window.append(frame)
        window.removeAll { $0.time <= frame.time - Self.smoothingSeconds }
        let gaps = window.compactMap(\.midi).map { PitchMath.wrappedSemitones($0, from: Double(targetMidi)) * 100 }
        smoothedCents = gaps.count >= Self.minVoicedFrames ? PitchMath.median(gaps) : nil
        guard let cents = smoothedCents, abs(cents) <= SungNoteGrade.zoneCents else {
            heldSince = nil
            heldSeconds = 0
            return
        }
        let since = heldSince ?? frame.time
        heldSince = since
        heldSeconds = frame.time - since
    }
}
