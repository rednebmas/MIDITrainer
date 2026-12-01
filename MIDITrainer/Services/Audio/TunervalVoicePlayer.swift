import Foundation

/// Speaks Tunerval's bundled ElevenLabs clips through the shared engine, even when notes go to MIDI.
final class TunervalVoicePlayer: TunervalSpeaker {
    private let clips = ClipPlayer()

    func say(_ phrase: TunervalPhrase) -> TimeInterval {
        clips.play(phrase.resourceName)
    }
}
