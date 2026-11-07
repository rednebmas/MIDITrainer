import XCTest
@testable import MIDITrainer

final class KeyboardActivityTests: XCTestCase {
    func testAHeldKeySuspendsUntilTheReleaseTailEnds() {
        var keys = KeyboardActivity()
        XCTAssertFalse(keys.suspendsGrading(at: 0), "no keyboard, nothing suspended")
        keys.apply(.noteOn(57), at: 1)
        XCTAssertTrue(keys.suspendsGrading(at: 5))
        keys.apply(.noteOff(57), at: 5)
        XCTAssertTrue(keys.suspendsGrading(at: 5.29), "the strings are still decaying")
        XCTAssertFalse(keys.suspendsGrading(at: 5.3))
        XCTAssertEqual(keys.soundingNotes, [])
    }

    func testTheTailStartsAtTheLastRelease() {
        var keys = KeyboardActivity()
        keys.apply(.noteOn(57), at: 0)
        keys.apply(.noteOn(60), at: 0)
        keys.apply(.noteOff(57), at: 1)
        XCTAssertTrue(keys.suspendsGrading(at: 2), "C4 is still down")
        keys.apply(.noteOff(60), at: 2)
        XCTAssertTrue(keys.suspendsGrading(at: 2.2))
        XCTAssertFalse(keys.suspendsGrading(at: 2.31))
        keys.apply(.noteOn(62), at: 2.1)
        XCTAssertTrue(keys.suspendsGrading(at: 9), "a new key cancels the tail")
    }

    func testTheSustainPedalKeepsReleasedNotesSounding() {
        var keys = KeyboardActivity()
        keys.apply(.sustain(isDown: true), at: 0)
        XCTAssertTrue(keys.suspendsGrading(at: 0.5), "the pedal alone counts as keys held")
        keys.apply(.noteOn(57), at: 1)
        keys.apply(.noteOff(57), at: 1.2)
        XCTAssertEqual(keys.soundingNotes, [57], "still sounding under the pedal")
        XCTAssertTrue(keys.suspendsGrading(at: 4))
        keys.apply(.sustain(isDown: false), at: 4)
        XCTAssertEqual(keys.soundingNotes, [])
        XCTAssertTrue(keys.suspendsGrading(at: 4.2))
        XCTAssertFalse(keys.suspendsGrading(at: 4.3))
    }

    func testReStrikingASustainedNoteMakesItPressedAgain() {
        var keys = KeyboardActivity()
        keys.apply(.sustain(isDown: true), at: 0)
        keys.apply(.noteOn(57), at: 0)
        keys.apply(.noteOff(57), at: 0.5)
        keys.apply(.noteOn(57), at: 1)
        keys.apply(.sustain(isDown: false), at: 1.5)
        XCTAssertEqual(keys.soundingNotes, [57], "pressed again, so the pedal release doesn't silence it")
    }
}
