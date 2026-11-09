import CoreMIDI
import Foundation

nonisolated enum BLEMIDIPacket {
    static func messages(from packet: [UInt8]) -> [UInt8] {
        guard packet.count > 1, packet[0] & 0xC0 == 0x80 else { return [] }
        var output: [UInt8] = []
        var status: UInt8?
        var data: [UInt8] = []
        var expectingTimestamp = true
        for byte in packet.dropFirst() {
            if byte & 0x80 == 0 {
                guard let current = status else { continue }
                data.append(byte)
                if data.count == dataLength(current) {
                    output += [current] + data
                    data = []
                    expectingTimestamp = true
                }
            } else if expectingTimestamp {
                expectingTimestamp = false
            } else {
                status = byte < 0xF0 ? byte : nil
                data = []
                expectingTimestamp = status == nil
            }
        }
        return output
    }

    static func packet(for message: [UInt8]) -> [UInt8] {
        [0x80, 0x80] + message
    }

    static func endpointID(for peripheral: UUID) -> MIDIUniqueID {
        let bytes = peripheral.uuid
        let bits = UInt32(bytes.0) << 24 | UInt32(bytes.1) << 16 | UInt32(bytes.2) << 8 | UInt32(bytes.3)
        return MIDIUniqueID(bitPattern: bits)
    }

    private static func dataLength(_ status: UInt8) -> Int {
        (0xC0...0xDF).contains(status) ? 1 : 2
    }
}
