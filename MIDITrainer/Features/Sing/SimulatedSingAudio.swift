#if DEBUG
import Foundation

/// Drives the real tracker with a synthetic voice that slides in sharp, then wobbles in the zone, so the Sing UI can be exercised
/// where no mic exists. Enabled with the `-simulatedSinging` launch argument; Debug only.
final class SimulatedSingAudio: SingAudio {
    private static let sampleRate = 16_000.0
    private static let tick = 0.02
    private static let offsetCents = 12.0
    private static let entryOffsetCents = 45.0
    private static let entrySeconds = 2.0
    private static let wobbleCents = 28.0
    private static let wobbleHz = 5.0

    private var timer: Timer?
    private var tracker = PitchTracker(sampleRate: sampleRate)
    private var midi: Double?
    private var target: Double?
    private var singing = false
    private var phase = 0.0
    private var sampleIndex = 0
    private var singingStartIndex = 0
    private var onFrames: (@MainActor ([PitchFrame]) -> Void)?

    var outputIsHeadphones: Bool { false }

    func requestPermission() async -> Bool { true }

    func begin(onFrames: @escaping @MainActor ([PitchFrame]) -> Void, onInterrupted: @escaping @MainActor () -> Void) throws {
        self.onFrames = onFrames
        timer = Timer.scheduledTimer(withTimeInterval: Self.tick, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.emit() }
        }
    }

    func end() {
        timer?.invalidate()
        timer = nil
        onFrames = nil
    }

    func playReference(midiNote: Int) {
        midi = Double(midiNote)
        singing = false
    }

    func prepareToListen(for target: Int) {
        self.target = Double(target)
    }

    func stopReference() {
        guard !singing else { return }
        singing = true
        singingStartIndex = sampleIndex
    }

    private func emit() {
        let samples = (0..<Int(Self.sampleRate * Self.tick)).map { _ in nextSample() }
        onFrames?(tracker.append(samples))
    }

    private func nextSample() -> Float {
        sampleIndex += 1
        guard singing, let midi = target ?? midi else { return 0 }
        let time = Double(sampleIndex) / Self.sampleRate
        let wobble = Self.wobbleCents / 2 * sin(2 * .pi * Self.wobbleHz * time)
        let sung = Double(sampleIndex - singingStartIndex) / Self.sampleRate
        let entry = Self.entryOffsetCents * max(0, 1 - sung / Self.entrySeconds)
        phase += 2 * .pi * PitchMath.hz(fromMidi: midi + (Self.offsetCents + entry + wobble) / 100) / Self.sampleRate
        return Float(0.3 * sin(phase))
    }
}
#endif
