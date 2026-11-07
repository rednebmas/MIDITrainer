import XCTest
@testable import MIDITrainer

final class SingHoldTests: XCTestCase {
    private let step = PitchTracker.frameStep

    private func frames(seconds: Double, from start: Double = 0, midi: (Double) -> Double?) -> [PitchFrame] {
        (0..<Int((seconds / step).rounded())).map { index in
            let time = start + Double(index) * step
            return PitchFrame(time: time, midi: midi(time))
        }
    }

    private func vibrato(center: Double, widthCents: Double = 32, hz: Double = 5) -> (Double) -> Double? {
        { 45 + (center + widthCents / 2 * sin(2 * .pi * hz * $0)) / 100 }
    }

    func testVibratoAroundAnInZoneCenterHolds() {
        var detector = HoldDetector(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 1.4, midi: vibrato(center: 12)).forEach { detector.append($0) }
        XCTAssertTrue(detector.isComplete, "a 32c, 5 Hz wobble around +12c must not break the hold")
        XCTAssertEqual(detector.smoothedCents ?? 99, 12, accuracy: 8)
    }

    func testWideVibratoHoldsWhenItsCenterIsNearTheTarget() {
        var detector = HoldDetector(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 1.4, midi: vibrato(center: 5, widthCents: 50)).forEach { detector.append($0) }
        XCTAssertTrue(detector.isComplete)
    }

    func testCenterDriftingOutResetsProgress() {
        var detector = HoldDetector(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 0.8, midi: vibrato(center: 5)).forEach { detector.append($0) }
        XCTAssertGreaterThan(detector.progress, 0.4)
        frames(seconds: 0.5, from: 0.8, midi: vibrato(center: 45)).forEach { detector.append($0) }
        XCTAssertEqual(detector.progress, 0, "a sharp center resets the hold")
        XCTAssertGreaterThan(detector.smoothedCents ?? 0, 25)
        frames(seconds: 0.9, from: 1.3, midi: vibrato(center: 5)).forEach { detector.append($0) }
        XCTAssertFalse(detector.isComplete, "the hold restarts from zero")
        frames(seconds: 0.5, from: 2.2, midi: vibrato(center: 5)).forEach { detector.append($0) }
        XCTAssertTrue(detector.isComplete)
    }

    func testAnyOctaveCountsAndSilenceResets() {
        var detector = HoldDetector(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 0.6, midi: { _ in 57.05 }).forEach { detector.append($0) }
        XCTAssertGreaterThan(detector.progress, 0.2)
        frames(seconds: 0.3, from: 0.6, midi: { _ in nil }).forEach { detector.append($0) }
        XCTAssertEqual(detector.progress, 0)
    }

    func testRecorderFinishesOnceHeldAndTimesTheAttempt() throws {
        var recorder = SungNoteRecorder(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 1, midi: { _ in nil }).forEach { recorder.append($0) }
        frames(seconds: 1, from: 1, midi: { _ in 45.6 }).forEach { recorder.append($0) }
        XCTAssertEqual(recorder.status, .singing, "on the wrong pitch it keeps listening instead of cutting off")
        frames(seconds: 2, from: 2, midi: vibrato(center: 8)).forEach { recorder.append($0) }
        guard case .finished(.held(let grade, let seconds)) = recorder.status else { return XCTFail("expected a hold") }
        XCTAssertEqual(seconds, 3.12, accuracy: 0.05, "from the first frame: silence, wrong note, 13 frames to smooth, then a 1 s hold")
        XCTAssertEqual(grade.centerCents, 8, accuracy: 4, "graded over the held window only, not the 60c-sharp start")
        XCTAssertEqual(grade.wobbleCents ?? 0, 30, accuracy: 5)
    }

    func testGradeIgnoresTheSlideInAndCoversOnlyTheHold() throws {
        var recorder = SungNoteRecorder(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 1.5, midi: { 45 + (60 - 40 * $0) / 100 }).forEach { recorder.append($0) }
        frames(seconds: 2, from: 1.5, midi: vibrato(center: 5)).forEach { recorder.append($0) }
        guard case .finished(.held(let grade, _)) = recorder.status else { return XCTFail("expected a hold") }
        XCTAssertEqual(grade.centerCents, 5, accuracy: 4)
        XCTAssertGreaterThan(grade.zoneShare, 0.9)
        let wholeAttempt = try XCTUnwrap(SungNoteGrade(frames: recorder.frames, targetMidi: 45))
        XCTAssertGreaterThan(wholeAttempt.centerCents, grade.centerCents + 5, "the whole attempt would include the sharp slide")
    }

    func testSixSecondsOfSilenceStops() {
        var waiting = SungNoteRecorder(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 6.01, midi: { _ in nil }).forEach { waiting.append($0) }
        XCTAssertEqual(waiting.status, .finished(.silent))

        var stoppedSinging = SungNoteRecorder(targetMidi: 45, holdSeconds: 1)
        frames(seconds: 1, midi: { _ in 47 }).forEach { stoppedSinging.append($0) }
        frames(seconds: 5.9, from: 1, midi: { _ in nil }).forEach { stoppedSinging.append($0) }
        XCTAssertEqual(stoppedSinging.status, .singing)
        stoppedSinging.markGap()
        frames(seconds: 3, from: 6.9, midi: { _ in nil }).forEach { stoppedSinging.append($0) }
        XCTAssertEqual(stoppedSinging.status, .singing, "a replay gap restarts the silence timer")
        frames(seconds: 3.1, from: 9.9, midi: { _ in nil }).forEach { stoppedSinging.append($0) }
        XCTAssertEqual(stoppedSinging.status, .finished(.silent))
    }

    func testTrackedVoiceWithVibratoHolds() {
        let rate = 16_000.0
        var phase = 0.0
        let samples: [Float] = (0..<Int(rate * 2)).map { index in
            let time = Double(index) / rate
            phase += 2 * .pi * PitchMath.hz(fromMidi: vibrato(center: 10)(time)!) / rate
            return Float(0.3 * sin(phase))
        }
        var recorder = SungNoteRecorder(targetMidi: 57, holdSeconds: 1)
        PitchTracker(sampleRate: rate).append(samples).forEach { recorder.append($0) }
        guard case .finished(.held(let grade, _)) = recorder.status else { return XCTFail("expected a hold") }
        XCTAssertEqual(grade.centerCents, 10, accuracy: 3)
        XCTAssertEqual(grade.wobbleCents ?? 0, 31, accuracy: 3)
    }
}
