import AVFoundation

/// Plays short bundled clips through the shared engine, so the session stays single.
final class ClipPlayer {
    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)

    private let player = AVAudioPlayerNode()
    private let piano: PianoSamplePlayer
    private var clips: [String: AVAudioPCMBuffer] = [:]

    init(piano: PianoSamplePlayer = .shared) {
        self.piano = piano
        if let format = Self.format {
            piano.attach(player, format: format)
        }
    }

    /// Starts the 44.1 kHz mono mp3 of that name, in place of the clip before it, and returns its length in
    /// seconds: 0 when it can't be played.
    @discardableResult
    func play(_ name: String) -> TimeInterval {
        piano.ensureRunning()
        guard piano.isRunning, let clip = clip(named: name) else { return 0 }
        player.stop()
        player.scheduleBuffer(clip)
        player.play()
        return Double(clip.frameLength) / clip.format.sampleRate
    }

    private func clip(named name: String) -> AVAudioPCMBuffer? {
        if let cached = clips[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
              let file = try? AVAudioFile(forReading: url),
              file.processingFormat == Self.format,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return nil }
        clips[name] = buffer
        return buffer
    }
}
