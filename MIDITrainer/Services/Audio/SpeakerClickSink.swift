import AVFoundation
import os

/// The click from this device's own speaker, for a piano with no MIDI. It plays on the shared piano engine,
/// each click handed over ahead of time and placed on its exact moment.
nonisolated final class SpeakerClickSink: TrackSink, @unchecked Sendable {
    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private static let seconds = 0.03

    let lead = 0.2
    private let player = AVAudioPlayerNode()
    private let piano: PianoSamplePlayer
    private let log: AudioLog
    /// Whose click this is, named on each line of the log.
    private let owner: String
    private let outputDelay: TimeInterval
    private let tally = OSAllocatedUnfairLock(initialState: ClickTally())

    @MainActor
    init(piano: PianoSamplePlayer = .shared, log: AudioLog = .shared, owner: String = "click") {
        self.piano = piano
        self.log = log
        self.owner = owner
        if let format = Self.format { piano.attach(player, format: format) }
        piano.ensureRunning()
        outputDelay = AVAudioSession.sharedInstance().outputLatency
    }

    /// Every other sound starts a stopped engine before it plays. A click can't, from the metronome's queue,
    /// so the engine is started here as each run of clicks begins.
    @MainActor
    func wake() {
        piano.ensureRunning()
        log.note("speaker click for \(owner): the engine is \(piano.isRunning ? "running" : "NOT running"), \(AudioSessionMode.state)")
    }

    func play(_ click: MetronomeClick) {
        guard player.engine?.isRunning == true, let buffer = Self.buffer(for: click) else { return count { $0.drop() } }
        if !player.isPlaying { player.play() }
        let run = tally.withLock { $0.run }
        let moment = AVAudioTime(hostTime: HostClock.ticks(seconds: click.time - outputDelay))
        player.scheduleBuffer(buffer, at: moment, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            let late = HostClock.now() - click.time
            self?.count { $0.play(inRun: run, late: late) }
        }
        count { $0.schedule() }
    }

    func silence() {
        count { $0.end() }
        player.stop()
    }

    private func count(_ change: @Sendable (inout ClickTally) -> String?) {
        if let line = tally.withLock(change) { log.note("\(line) (\(owner))") }
    }

    private static func pitch(of kind: MetronomeClick.Kind) -> Double {
        switch kind {
        case .one: 1760
        case .beat: 1175
        case .offbeat: 880
        }
    }

    /// A short tick that dies away, loud enough to hear over a piano.
    private static func buffer(for click: MetronomeClick) -> AVAudioPCMBuffer? {
        guard let format, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * format.sampleRate)),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = buffer.frameCapacity
        let step = 2 * Double.pi * pitch(of: click.kind) / format.sampleRate
        let loudness = click.level * (click.kind == .offbeat ? 0.5 : 0.9)
        for frame in 0..<Int(buffer.frameLength) {
            let fade = exp(-6 * Double(frame) / Double(buffer.frameLength))
            samples[frame] = Float(sin(step * Double(frame)) * fade * loudness)
        }
        return buffer
    }
}
