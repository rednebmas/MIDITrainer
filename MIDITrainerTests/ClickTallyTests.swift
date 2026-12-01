import XCTest
@testable import MIDITrainer

final class ClickTallyTests: XCTestCase {
    func testAHealthyRunSaysWhenItsFirstClickIsHeardAndSumsUpAtTheEnd() {
        var tally = ClickTally()
        XCTAssertNil(tally.schedule())
        XCTAssertEqual(tally.play(inRun: 0, late: 0.04), "the first click reached the speaker")
        XCTAssertNil(tally.schedule())
        XCTAssertNil(tally.play(inRun: 0, late: 0.04))
        XCTAssertEqual(tally.end(), "click run ended: 2 scheduled, 2 reached the speaker, 0 dropped")
    }

    func testClicksDroppedBecauseTheEngineIsStoppedAreSaidOnceAndCounted() {
        var tally = ClickTally()
        XCTAssertEqual(tally.drop(), "click dropped: the engine is not running")
        XCTAssertNil(tally.drop())
        XCTAssertEqual(tally.end(), "click run ended: 0 scheduled, 0 reached the speaker, 2 dropped")
    }

    func testClicksThatAreScheduledAndNeverPlayedAreSaid() {
        var tally = ClickTally()
        let lines = (0..<12).compactMap { _ in tally.schedule() }
        XCTAssertEqual(lines, ["8 clicks scheduled and none has reached the speaker"])
    }

    func testAClickCancelledByStoppingThePlayerIsNotCountedAsPlayed() {
        var tally = ClickTally()
        _ = tally.schedule()
        XCTAssertNil(tally.play(inRun: 0, late: -0.18), "reported before its time: cancelled")
        XCTAssertEqual(tally.end(), "click run ended: 1 scheduled, 0 reached the speaker, 0 dropped")
        XCTAssertNil(tally.play(inRun: 0, late: 0.04), "reported after its run ended")
        XCTAssertEqual(tally, ClickTally(run: 1))
    }

    func testARunWithNoClicksLeavesNoLine() {
        var tally = ClickTally()
        XCTAssertNil(tally.end())
    }
}
