import Foundation

nonisolated enum SingAttemptOutcome: Equatable {
    case held(SungNoteGrade, secondsToHold: TimeInterval)
    case silent
    case skipped
}

/// Follows one sung attempt from pitch frames alone: it finds the voice onset, finishes and
/// grades the held window once the note has been held in the zone, and gives up after six
/// seconds without voice.
nonisolated struct SungNoteRecorder {
    enum Status: Equatable {
        case waitingForVoice
        case singing
        case finished(SingAttemptOutcome)
    }

    static let silenceStopSeconds = 6.0
    private static let onsetFrames = 5

    let targetMidi: Int
    private(set) var frames: [PitchFrame] = []
    private(set) var status: Status = .waitingForVoice
    private(set) var hold: HoldDetector
    private var startTime: TimeInterval?
    private var silenceSince: TimeInterval?
    private var voicedRun: [PitchFrame] = []

    init(targetMidi: Int, holdSeconds: TimeInterval) {
        self.targetMidi = targetMidi
        hold = HoldDetector(targetMidi: targetMidi, holdSeconds: holdSeconds)
    }

    mutating func append(_ frame: PitchFrame) {
        guard !isFinished else { return }
        let start = startTime ?? frame.time
        startTime = start
        silenceSince = frame.midi == nil ? (silenceSince ?? frame.time) : frame.time
        hold.append(frame)
        recordFrame(frame)
        if status == .singing, hold.isComplete, let grade = heldWindowGrade() {
            status = .finished(.held(grade, secondsToHold: frame.time - start))
        } else if frame.time - (silenceSince ?? frame.time) >= Self.silenceStopSeconds {
            status = .finished(.silent)
        }
    }

    /// After a pause in grading (a replay through the speaker, or keys sounding): drops any
    /// partial hold, restarts the silence timer, and breaks held stretches so wobble isn't
    /// measured across the gap.
    mutating func markGap() {
        hold = HoldDetector(targetMidi: targetMidi, holdSeconds: hold.holdSeconds)
        silenceSince = nil
        voicedRun = []
        if status == .singing, let last = frames.last {
            frames.append(PitchFrame(time: last.time + PitchTracker.frameStep, midi: nil))
        }
    }

    /// Grades only the window the note was held for, so the slide in doesn't skew it.
    private func heldWindowGrade() -> SungNoteGrade? {
        guard let since = hold.heldSince else { return nil }
        return SungNoteGrade(window: frames.filter { $0.time >= since }, targetMidi: targetMidi)
    }

    private var isFinished: Bool {
        if case .finished = status { return true }
        return false
    }

    private mutating func recordFrame(_ frame: PitchFrame) {
        guard status == .waitingForVoice else { return frames.append(frame) }
        voicedRun = frame.midi == nil ? [] : voicedRun + [frame]
        if voicedRun.count >= Self.onsetFrames {
            frames = voicedRun
            status = .singing
        }
    }
}
