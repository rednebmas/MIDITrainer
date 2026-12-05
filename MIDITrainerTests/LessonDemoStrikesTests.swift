import XCTest
@testable import MIDITrainer

/// The keys a demo launch asks for in place of a section's written notes. Two bars of four.
final class LessonDemoStrikesTests: XCTestCase {
    private let bars = [LessonFixtures.bar(1, beat: 0, beats: 4), LessonFixtures.bar(2, beat: 4, beats: 4, page: 2)]

    private func notes(_ asked: String?, in bars: [LessonBar]? = nil) -> [LessonNote]? {
        let environment = asked.map { ["LESSON_DEMO_STRIKES": $0] } ?? [:]
        return LessonDemoStrikes(environment)?.notes(in: bars ?? self.bars)
    }

    private func places(_ notes: [LessonNote]?) -> [String] {
        (notes ?? []).map { "\($0.midi)@\($0.beat) bar \($0.bar)" }
    }

    func testEachPairIsAKeyOnASectionBeatInTheBarItFallsIn() {
        XCTAssertEqual(places(notes("0:40,1:68,4.5:35")), ["40@0.0 bar 1", "68@1.0 bar 1", "35@4.5 bar 2"])
    }

    func testTheyAreHisToStrikeOnTheBeatAsked() throws {
        let note = try XCTUnwrap(notes("4.5:35")?.first)

        XCTAssertTrue(note.isTarget)
        XCTAssertEqual(note.strikeBeat, 4.5)
        XCTAssertEqual(note.page, 2)
    }

    func testTheyArePlayedInTheOrderOfTheirBeats() {
        XCTAssertEqual(places(notes("4:35,0:40,1:68")), ["40@0.0 bar 1", "68@1.0 bar 1", "35@4.0 bar 2"])
    }

    func testKeysOnOneBeatAreAllStruck() {
        XCTAssertEqual(places(notes("0:40,0:68")), ["40@0.0 bar 1", "68@0.0 bar 1"])
    }

    func testEachHasItsOwnName() {
        let ids = (notes("0:40,0:40,1:40") ?? []).map(\.id)

        XCTAssertEqual(Set(ids).count, 3)
    }

    func testAListWrittenByHandMayPutEachOnALineOfItsOwn() {
        XCTAssertEqual(places(notes("0:40 1:68\n4.5:35\n")), ["40@0.0 bar 1", "68@1.0 bar 1", "35@4.5 bar 2"])
    }

    func testWhatIsNotAKeyOnABeatIsLeftOut() {
        XCTAssertEqual(places(notes("0:40,x:68,2,3:300,:35, 1:71 ")), ["40@0.0 bar 1", "71@1.0 bar 1"])
    }

    func testABeatOutsideTheBarsBeingPlayedIsLeftOut() {
        XCTAssertEqual(places(notes("0:40,4:35,8:44", in: [bars[1]])), ["35@4.0 bar 2"])
    }

    func testNothingAskedIsNoStrikes() {
        XCTAssertNil(notes(nil))
        XCTAssertNil(notes(""))
        XCTAssertNil(notes("nothing"))
    }
}
