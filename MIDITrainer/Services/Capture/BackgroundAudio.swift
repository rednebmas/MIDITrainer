import Foundation

/// When the piano's audio engine should run. In the foreground, always. In the background, only while the
/// keyboard is in use: a running engine keeps iOS from suspending the app, so MIDI keeps arriving and the
/// keyboard can sound through the device. Once the keyboard goes quiet the engine stops and the app sleeps.
nonisolated struct BackgroundAudioPolicy: Equatable {
    /// A minute longer than the silence that ends a session, so the session is closed and on its way to the server before the app sleeps.
    var quietLimit = CaptureRecorder.Limits().silence + 60
    var inBackground = false
    var lastPlayedAt: Date?

    func engineShouldRun(at now: Date) -> Bool {
        guard inBackground else { return true }
        guard let lastPlayedAt else { return false }
        return now.timeIntervalSince(lastPlayedAt) < quietLimit
    }
}

/// Applies `BackgroundAudioPolicy` to the shared piano engine.
final class BackgroundAudioKeeper {
    /// Called with whether the engine is running, each time the policy starts or stops it in the background.
    var onChange: (Bool) -> Void = { _ in }

    private let piano: PianoSamplePlayer
    private var policy: BackgroundAudioPolicy
    private var isHeldOff = false

    init(piano: PianoSamplePlayer = .shared, startsInBackground: Bool) {
        self.piano = piano
        policy = BackgroundAudioPolicy(inBackground: startsInBackground)
        apply()
    }

    func keyboardPlayed() {
        policy.lastPlayedAt = Date()
        apply()
    }

    func moved(toBackground inBackground: Bool) {
        policy.inBackground = inBackground
        apply()
    }

    func apply() {
        let shouldRun = policy.engineShouldRun(at: Date())
        guard shouldRun == isHeldOff else { return }
        isHeldOff = !shouldRun
        if shouldRun {
            piano.resume()
        } else {
            try? piano.suspend()
        }
        if policy.inBackground { onChange(piano.isRunning) }
    }
}
