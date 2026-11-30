import XCTest
@testable import MIDITrainer

/// The cases of Memory Flash's `bleClock.test.ts`: both clocks must place a note the same way.
final class BLEMIDIClockTests: XCTestCase {
    func testKeepsTimeAcrossThe8192SecondWrapOfTheKeyboardClock() {
        var clock = BLEMIDIClock()
        XCTAssertEqual(clock.place([8000], received: 0), [0])
        XCTAssertEqual(clock.place([308], received: 500), [500])
        XCTAssertEqual(clock.place([116], received: 16692), [16692])
    }

    func testNotesDeliveredLateInOneBatchKeepTheSpacingTheyWerePlayedWith() {
        var clock = BLEMIDIClock()
        _ = clock.place([1000], received: 100)
        _ = clock.place([1050], received: 150)
        XCTAssertEqual(clock.place([1100, 1150], received: 400), [200, 250])
    }

    func testNeverPlacesAMessageAfterItsPacketWasReceived() {
        var clock = BLEMIDIClock()
        _ = clock.place([1000], received: 100)
        XCTAssertEqual(clock.place([1050], received: 120), [120])
        XCTAssertEqual(clock.place([1060], received: 160), [130])
    }

    func testForgetsADeliveryDelayOnceItIsMoreThan30SecondsOld() {
        var clock = BLEMIDIClock()
        _ = clock.place([200], received: 0)
        XCTAssertEqual(clock.place([7332], received: 40000), [40000])
    }

    func testUsesReceiveTimesForAKeyboardWhoseClockNeverChanges() {
        var clock = BLEMIDIClock()
        XCTAssertEqual([100, 130, 400].map { clock.place([0], received: $0)[0] }, [100, 130, 400])
    }

    func testAPacketsMessagesCarryTheKeyboardsTimestamps() {
        let packet: [UInt8] = [0x81, 0x82, 0x90, 60, 100, 0x85, 0x80, 60, 0, 0x81, 0x90, 62, 90]
        XCTAssertEqual(BLEMIDIPacket.stamped(from: packet), [
            .init(stamp: 1 << 7 | 2, bytes: [0x90, 60, 100]),
            .init(stamp: 1 << 7 | 5, bytes: [0x80, 60, 0]),
            .init(stamp: 2 << 7 | 1, bytes: [0x90, 62, 90])
        ])
    }
}
