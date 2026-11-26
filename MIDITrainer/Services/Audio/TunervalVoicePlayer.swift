import AVFoundation

/// Speaks Tunerval's bundled ElevenLabs clips through the shared engine, even when notes go to MIDI.
final class TunervalVoicePlayer: TunervalSpeaker {
    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)

    private let player = AVAudioPlayerNode()
    private let piano: PianoSamplePlayer
    private var clips: [TunervalPhrase: AVAudioPCMBuffer] = [:]

    init(piano: PianoSamplePlayer = .shared) {
        self.piano = piano
        if let format = Self.format {
            piano.attach(player, format: format)
        }
    }

    func say(_ phrase: TunervalPhrase) -> TimeInterval {
        guard let clip = clip(for: phrase) else { return 0 }
        piano.ensureRunning()
        player.stop()
        player.scheduleBuffer(clip)
        player.play()
        return Double(clip.frameLength) / clip.format.sampleRate
    }

    private func clip(for phrase: TunervalPhrase) -> AVAudioPCMBuffer? {
        if let cached = clips[phrase] { return cached }
        guard let url = Bundle.main.url(forResource: phrase.resourceName, withExtension: "mp3"),
              let file = try? AVAudioFile(forReading: url),
              file.processingFormat == Self.format,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return nil }
        clips[phrase] = buffer
        return buffer
    }
}
