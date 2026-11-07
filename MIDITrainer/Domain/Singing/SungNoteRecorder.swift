import Foundation

/// Decides, from pitch frames alone, when a sung attempt started and when it is over.
nonisolated struct SungNoteRecorder {
    enum Status: Equatable {
        case waitingForVoice
        case singing
        case finished(SungNoteGrade?)
    }

    static let holdSeconds = 3.0
    static let voiceTimeoutSeconds = 6.0
    static let silenceEndSeconds = 0.6
    private static let onsetFrames = 5

    let targetMidi: Int
    private(set) var frames: [PitchFrame] = []
    private(set) var status: Status = .waitingForVoice
    private var startTime: TimeInterval?
    private var voicedRun: [PitchFrame] = []
    private var lastVoicedTime: TimeInterval?

    init(targetMidi: Int) {
        self.targetMidi = targetMidi
    }

    mutating func append(_ frame: PitchFrame) {
        switch status {
        case .waitingForVoice: appendWhileWaiting(frame)
        case .singing: appendWhileSinging(frame)
        case .finished: break
        }
    }

    private mutating func appendWhileWaiting(_ frame: PitchFrame) {
        let start = startTime ?? frame.time
        startTime = start
        voicedRun = frame.midi == nil ? [] : voicedRun + [frame]
        if voicedRun.count >= Self.onsetFrames {
            frames = voicedRun
            lastVoicedTime = frame.time
            status = .singing
        } else if frame.time - start >= Self.voiceTimeoutSeconds {
            status = .finished(nil)
        }
    }

    private mutating func appendWhileSinging(_ frame: PitchFrame) {
        frames.append(frame)
        if frame.midi != nil { lastVoicedTime = frame.time }
        let onset = frames.first?.time ?? frame.time
        let lastVoiced = lastVoicedTime ?? frame.time
        if frame.time - onset >= Self.holdSeconds || frame.time - lastVoiced >= Self.silenceEndSeconds {
            status = .finished(SungNoteGrade(frames: frames, targetMidi: targetMidi))
        }
    }
}
