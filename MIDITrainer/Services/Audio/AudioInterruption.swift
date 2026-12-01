import AVFoundation

/// What an `AVAudioSession.interruptionNotification` says. Dictating into a text field is one: iOS takes the
/// app's audio away while it listens.
nonisolated struct AudioInterruption: Equatable, Sendable {
    let hasEnded: Bool
    /// iOS says the audio may carry on. It is not always said, so nothing here waits for it.
    let shouldResume: Bool

    init(_ notification: Notification) {
        let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        hasEnded = type == AVAudioSession.InterruptionType.ended.rawValue
        shouldResume = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
    }

    var summary: String {
        hasEnded ? "interruption ended (should resume: \(shouldResume))" : "interruption began"
    }
}
