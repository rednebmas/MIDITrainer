import XCTest
@testable import MIDITrainer

final class PacketClockTests: XCTestCase {
    func testATimeThatIsNotBehindItsArrivalIsBelieved() {
        var clock = PacketClock()
        XCTAssertEqual(clock.place(stamped: 10.02, received: 10), 10.02, "sent ahead of its moment, as the demo keyboard's are")
        XCTAssertEqual(clock.place(stamped: 11, received: 11), 11)
        XCTAssertEqual(clock.place(stamped: 12, received: 12.03), 12, "this one was held up, and the clock is not behind")
    }

    func testAClockThatHasFallenBehindIsMovedUpToTheArrivals() {
        var clock = PacketClock()
        XCTAssertEqual(clock.place(stamped: 9.77, received: 10), 10, accuracy: 1e-9)
        XCTAssertEqual(clock.place(stamped: 10.77, received: 11), 11, accuracy: 1e-3)
    }

    func testAPacketDeliveredLateKeepsTheSpacingItWasPlayedWith() {
        var clock = PacketClock()
        _ = clock.place(stamped: 9.77, received: 10)
        XCTAssertEqual(clock.place(stamped: 10.27, received: 10.56), 10.5, accuracy: 1e-3, "half a second after the first, though it came 60 ms late")
    }

    func testAClockThatHasCaughtUpIsFollowedAtOnce() {
        var clock = PacketClock()
        _ = clock.place(stamped: 9.77, received: 10)
        XCTAssertEqual(clock.place(stamped: 19.994, received: 20), 20, accuracy: 1e-9, "the keyboard was connected again")
    }

    func testAfterAShortPauseTheOldGapStillServesTrustedALittleLess() {
        var clock = PacketClock()
        _ = clock.place(stamped: 9.77, received: 10)
        let placed = clock.place(stamped: 129.8, received: 130.054)
        XCTAssertEqual(placed, 130.042, accuracy: 1e-4, "two minutes on: the gap of 230 ms and 12 more, not the 254 this packet took")
    }

    func testAfterALongPauseTheNextPacketIsMeasuredByItself() {
        var clock = PacketClock()
        _ = clock.place(stamped: 9.77, received: 10)
        XCTAssertEqual(clock.place(stamped: 199.75, received: 200.02), 200.02, accuracy: 1e-9, "the old gap is three minutes stale")
    }

    /// Sam's keys on the night nothing turned green (MIDI capture, 23:47:51 to 23:47:55), in seconds from the
    /// first One of bars 9 to 12 at 60: the time CoreMIDI gave each key, when it arrived, and the beat he
    /// played it on. He was on the click, and CoreMIDI's times were 230 ms before the arrivals.
    func testSamsKeysOnTheNightCoreMIDIsClockWas230MillisecondsBehind() {
        var clock = PacketClock()
        let keys = [(-0.182, 0.050, 0.0), (0.838, 1.069, 1.0), (0.846, 1.078, 1.0), (0.848, 1.078, 1.0), (2.820, 3.056, 3.0)]
        for (stamped, received, beat) in keys {
            XCTAssertGreaterThan(abs(stamped - beat), 0.15, "by CoreMIDI's time he was far too early to count")
            XCTAssertEqual(clock.place(stamped: stamped, received: received), beat, accuracy: 0.08)
        }
    }
}
