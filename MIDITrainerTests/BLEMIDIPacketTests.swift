import XCTest
@testable import MIDITrainer

final class BLEMIDIPacketTests: XCTestCase {
    func testASingleNoteOn() {
        XCTAssertEqual(BLEMIDIPacket.messages(from: [0x80, 0x80, 0x90, 60, 100]), [0x90, 60, 100])
    }

    func testSeveralMessagesEachWithATimestamp() {
        let packet: [UInt8] = [0x81, 0x82, 0x90, 60, 100, 0x83, 0x80, 60, 0, 0x84, 0xB0, 64, 127]
        XCTAssertEqual(BLEMIDIPacket.messages(from: packet), [0x90, 60, 100, 0x80, 60, 0, 0xB0, 64, 127])
    }

    func testRunningStatusWithAndWithoutTimestamps() {
        let packet: [UInt8] = [0x80, 0x80, 0x90, 60, 100, 62, 90, 0x81, 64, 80]
        XCTAssertEqual(BLEMIDIPacket.messages(from: packet), [0x90, 60, 100, 0x90, 62, 90, 0x90, 64, 80])
    }

    func testTwoByteMessages() {
        XCTAssertEqual(BLEMIDIPacket.messages(from: [0x80, 0x80, 0xC0, 5, 0x80, 0x90, 60, 1]), [0xC0, 5, 0x90, 60, 1])
    }

    func testSystemMessagesAndSysExAreDropped() {
        let packet: [UInt8] = [0x80, 0x80, 0xF8, 0x80, 0xF0, 1, 2, 3, 0x80, 0xF7, 0x81, 0x90, 60, 100]
        XCTAssertEqual(BLEMIDIPacket.messages(from: packet), [0x90, 60, 100])
    }

    func testMalformedPacketsYieldNothing() {
        XCTAssertEqual(BLEMIDIPacket.messages(from: []), [])
        XCTAssertEqual(BLEMIDIPacket.messages(from: [0x90, 60, 100]), [])
        XCTAssertEqual(BLEMIDIPacket.messages(from: [0x80, 0x80, 0x90, 60]), [])
    }

    func testEncodingRoundTrips() {
        let message: [UInt8] = [0x91, 64, 77]
        let packet = BLEMIDIPacket.packet(for: message)
        XCTAssertEqual(packet.count, 5)
        XCTAssertEqual(BLEMIDIPacket.messages(from: packet), message)
    }

    func testEndpointIDsAreStablePerPeripheral() {
        let id = UUID()
        XCTAssertEqual(BLEMIDIPacket.endpointID(for: id), BLEMIDIPacket.endpointID(for: id))
        XCTAssertNotEqual(BLEMIDIPacket.endpointID(for: id), BLEMIDIPacket.endpointID(for: UUID()))
    }
}
