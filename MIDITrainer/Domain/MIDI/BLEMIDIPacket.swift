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
        var reader = Reader(high: Int(packet[0] & 0x3F))
        for byte in packet.dropFirst() {
            if byte & 0x80 == 0 {
                reader.readData(byte)
            } else if reader.expectsTimestamp {
                reader.readTimestamp(byte)
            } else {
                reader.readStatus(byte)
            }
        }
        return reader.messages
    }

    /// The header byte carries the high 6 bits of the timestamp and each message's own byte the low 7.
    private struct Reader {
        var high: Int
        var low: Int?
        var status: UInt8?
        var data: [UInt8] = []
        var expectsTimestamp = true
        var messages: [Stamped] = []

        mutating func readData(_ byte: UInt8) {
            guard let status, let low else { return }
            data.append(byte)
            guard data.count == BLEMIDIPacket.dataLength(status) else { return }
            messages.append(Stamped(stamp: high << 7 | low, bytes: [status] + data))
            data = []
            expectsTimestamp = true
        }

        mutating func readTimestamp(_ byte: UInt8) {
            let next = Int(byte & 0x7F)
            if let low, next < low { high = (high + 1) & 0x3F }
            low = next
            expectsTimestamp = false
        }

        mutating func readStatus(_ byte: UInt8) {
            status = byte < 0xF0 ? byte : nil
            data = []
            expectsTimestamp = status == nil
        }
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
