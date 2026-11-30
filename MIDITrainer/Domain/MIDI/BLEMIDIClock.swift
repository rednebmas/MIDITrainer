import Foundation

/// Places Bluetooth MIDI messages in time from the keyboard's own 13-bit millisecond clock, as Memory Flash's
/// `bleClock.ts` does. The keyboard clock is mapped onto ours with the smallest delivery delay seen in the last
/// 30 seconds, so a packet delivered late or batched keeps the spacing it was played with. Until the keyboard's
/// clock has been seen to change (some adapters always send zero), messages stay at the time they were received.
nonisolated struct BLEMIDIClock {
    private static let wrap = 8192.0
    private static let memory = 30_000.0

    private var last: (keyboard: Double, received: Double)?
    private var offsets: [(received: Double, offset: Double)] = []
    private var firstStamp: Int?
    private var advances = false

    /// Where each message of one packet belongs, in the same milliseconds as `received`.
    mutating func place(_ stamps: [Int], received: Double) -> [Double] {
        guard let first = stamps.first else { return [] }
        firstStamp = firstStamp ?? first
        advances = advances || stamps.contains { $0 != firstStamp }
        let keyboard = unwrapped(stamps, received: received)
        let latest = keyboard[keyboard.count - 1]
        let offset = smallestOffset(received: received, offset: received - latest)
        last = (latest, received)
        guard advances else { return stamps.map { _ in received } }
        return keyboard.map { min($0 + offset, received) }
    }

    private func unwrapped(_ stamps: [Int], received: Double) -> [Double] {
        let first = Double(stamps[0])
        let expected = last.map { $0.keyboard + (received - $0.received) } ?? first
        var keyboard = first + Self.wrap * ((expected - first) / Self.wrap).rounded()
        return stamps.indices.map { index in
            if index > 0 {
                keyboard += (Double(stamps[index] - stamps[index - 1]) + Self.wrap).truncatingRemainder(dividingBy: Self.wrap)
            }
            return keyboard
        }
    }

    private mutating func smallestOffset(received: Double, offset: Double) -> Double {
        offsets.removeAll { $0.received <= received - Self.memory }
        offsets.append((received, offset))
        return offsets.map(\.offset).min() ?? offset
    }
}
