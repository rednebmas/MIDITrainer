import CoreMIDI
import Foundation

nonisolated enum BLEMIDIPacket {
    /// One channel message with the keyboard's 13-bit millisecond timestamp.
    struct Stamped: Equatable, Sendable {
        let stamp: Int
        let bytes: [UInt8]
    }

    static func messages(from packet: [UInt8]) -> [UInt8] {
        stamped(from: packet).flatMap(\.bytes)
    }

    static func stamped(from packet: [UInt8]) -> [Stamped] {
        guard packet.count > 1, packet[0] & 0xC0 == 0x80 else { return [] }
        var output: [Stamped] = []
        var high = Int(packet[0] & 0x3F)
        var low: Int?
        var status: UInt8?
        var data: [UInt8] = []
        var expectingTimestamp = true
        for byte in packet.dropFirst() {
            if byte & 0x80 == 0 {
                guard let current = status, let stampLow = low else { continue }
                data.append(byte)
                if data.count == dataLength(current) {
                    output.append(Stamped(stamp: high << 7 | stampLow, bytes: [current] + data))
                    data = []
                    expectingTimestamp = true
                }
            } else if expectingTimestamp {
                let next = Int(byte & 0x7F)
                if let stampLow = low, next < stampLow { high = (high + 1) & 0x3F }
                low = next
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
