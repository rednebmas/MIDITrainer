import XCTest
@testable import MIDITrainer

final class SingGradingTests: XCTestCase {
    private func frames(_ midi: [Double?], from start: TimeInterval = 0) -> [PitchFrame] {
        midi.enumerated().map { PitchFrame(time: start + Double($0) * PitchTracker.frameStep, midi: $1) }
    }

    func testWrappingCountsAnyOctave() {
        XCTAssertEqual(PitchMath.wrappedSemitones(57.1, from: 45), 0.1, accuracy: 1e-9)
        XCTAssertEqual(PitchMath.wrappedSemitones(44.8, from: 57), -0.2, accuracy: 1e-9)
        XCTAssertEqual(PitchMath.wrappedSemitones(50, from: 45), 5, accuracy: 1e-9)
        XCTAssertEqual(PitchMath.wrappedSemitones(52, from: 45), -5, accuracy: 1e-9)
    }

    func testGradeIgnoresTheSlideInAndMeasuresTheSettledNote() throws {
        let slide = (0..<25).map { Optional(44.0 + Double($0) / 25) }
        let settled = Array(repeating: Optional(57.2), count: 150)
        let grade = try XCTUnwrap(SungNoteGrade(frames: frames(slide + settled), targetMidi: 45))
        XCTAssertEqual(grade.centerCents, 20, accuracy: 0.5, "an octave up counts; the slide is skipped")
        XCTAssertEqual(grade.zoneShare, 1)
        XCTAssertEqual(grade.wobbleCents ?? -1, 0, accuracy: 0.5)
    }

    func testZoneShareCountsSettledTimeWithinTwentyFiveCents() throws {
        let inZone = Array(repeating: Optional(45.1), count: 75)
        let outOfZone = Array(repeating: Optional(45.4), count: 75)
        let entry = Array(repeating: Optional(45.0), count: 25)
        let grade = try XCTUnwrap(SungNoteGrade(frames: frames(entry + inZone + outOfZone), targetMidi: 45))
        XCTAssertEqual(grade.zoneShare, 0.5, accuracy: 0.01)
    }

    func testTooLittleSingingIsNotGraded() {
        XCTAssertNil(SungNoteGrade(frames: frames(Array(repeating: 45.0, count: 50)), targetMidi: 45))
        XCTAssertNil(SungNoteGrade(frames: frames(Array(repeating: nil, count: 300)), targetMidi: 45))
    }

    func testRecorderWaitsForVoiceThenFinishesAfterTheHold() throws {
        var recorder = SungNoteRecorder(targetMidi: 45)
        frames(Array(repeating: nil, count: 100) + [45.0, nil]).forEach { recorder.append($0) }
        XCTAssertEqual(recorder.status, .waitingForVoice, "a one-frame blip is not an onset")
        frames(Array(repeating: 45.0, count: 299), from: 1.02).forEach { recorder.append($0) }
        XCTAssertEqual(recorder.status, .singing)
        recorder.append(PitchFrame(time: 4.1, midi: 45))
        guard case .finished(let grade) = recorder.status else { return XCTFail("expected finish") }
        XCTAssertEqual(try XCTUnwrap(grade).centerCents, 0, accuracy: 0.01)
    }

    func testRecorderEndsEarlyOnSilenceAndTimesOutWithoutVoice() {
        var stopsEarly = SungNoteRecorder(targetMidi: 45)
        frames(Array(repeating: 45.0, count: 100) + Array(repeating: nil, count: 61)).forEach { stopsEarly.append($0) }
        guard case .finished(let grade) = stopsEarly.status else { return XCTFail("expected finish") }
        XCTAssertNotNil(grade)

        var silent = SungNoteRecorder(targetMidi: 45)
        frames(Array(repeating: nil, count: 601)).forEach { silent.append($0) }
        XCTAssertEqual(silent.status, .finished(nil))
    }
}
