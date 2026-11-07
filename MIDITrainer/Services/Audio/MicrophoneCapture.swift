import AVFoundation

/// Taps the mic on its own engine and turns audio into pitch frames off the main thread.
/// `start` and `stop` are called on the main thread; frames are delivered there too.
nonisolated final class MicrophoneCapture: @unchecked Sendable {
    enum CaptureError: Error {
        case noInput
    }

    private static let tapBufferFrames: AVAudioFrameCount = 1024

    private let analysisQueue = DispatchQueue(label: "com.sambender.miditrainer.mic", qos: .userInitiated)
    private var engine: AVAudioEngine?
    private var interruptionObserver: NSObjectProtocol?
    private var configurationObserver: NSObjectProtocol?
    private var onFrames: (@MainActor ([PitchFrame]) -> Void)?
    private var onInterrupted: (@MainActor () -> Void)?
    private var tracker: PitchTracker?
    private var nextFrameTime: TimeInterval = 0

    func start(
        onFrames: @escaping @MainActor ([PitchFrame]) -> Void,
        onInterrupted: @escaping @MainActor () -> Void
    ) throws {
        stop()
        self.onFrames = onFrames
        self.onInterrupted = onInterrupted
        nextFrameTime = 0
        try startEngine()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue { self?.reportInterrupted() }
        }
    }

    func stop() {
        interruptionObserver.map(NotificationCenter.default.removeObserver)
        interruptionObserver = nil
        stopEngine()
        onFrames = nil
        onInterrupted = nil
    }

    private func startEngine() throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CaptureError.noInput }

        analysisQueue.sync { tracker = PitchTracker(sampleRate: format.sampleRate, startTime: nextFrameTime) }
        input.installTap(onBus: 0, bufferSize: Self.tapBufferFrames, format: format) { [weak self] buffer, _ in
            self?.receive(buffer)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.restartAfterConfigurationChange()
        }
    }

    private func stopEngine() {
        configurationObserver.map(NotificationCenter.default.removeObserver)
        configurationObserver = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        analysisQueue.sync { tracker = nil }
    }

    private func receive(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        analysisQueue.async { [weak self] in self?.analyze(samples) }
    }

    private func analyze(_ samples: [Float]) {
        guard let frames = tracker?.append(samples), let last = frames.last else { return }
        nextFrameTime = last.time + PitchTracker.frameStep
        DispatchQueue.main.async { [weak self] in
            guard let onFrames = self?.onFrames else { return }
            MainActor.assumeIsolated { onFrames(frames) }
        }
    }

    /// A route or session change stops the engine and can change the input format,
    /// so rebuild it; frame times continue where they left off.
    private func restartAfterConfigurationChange() {
        guard engine?.isRunning == false else { return }
        stopEngine()
        do {
            try startEngine()
        } catch {
            reportInterrupted()
        }
    }

    private func reportInterrupted() {
        guard let onInterrupted else { return }
        MainActor.assumeIsolated { onInterrupted() }
    }
}
