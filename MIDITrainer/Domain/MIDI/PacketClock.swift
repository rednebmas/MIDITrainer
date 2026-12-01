import Foundation

/// Places CoreMIDI packets in time. A packet carries its own time, which keeps the spacing he played with
/// however late the packet is delivered. But CoreMIDI's clock for a Bluetooth keyboard drifts from ours:
/// after three hours connected, Sam's keys were stamped 230 ms before they arrived, and none of them counted.
/// So a packet's time is moved up by how far that clock is behind: the smallest gap between a packet's time and
/// its arrival, because a packet cannot arrive before it was sent. A gap is trusted less as it ages, since the
/// clock has drifted on, and after three minutes it is forgotten: the next packet is then measured by itself.
/// A time that is not behind its arrival is believed as it is.
nonisolated struct PacketClock {
    /// A gap older than this is no better than a packet's own, which the air can hold up for some 20 ms.
    private static let memory = 180.0
    /// How much a gap may have grown in each second since it was measured: more than two quartz clocks differ by.
    private static let drift = 0.0001

    private var gaps: [(received: TimeInterval, gap: TimeInterval)] = []

    /// When a packet belongs, from the time it carries and the moment it arrived, both in `HostClock` seconds.
    mutating func place(stamped: TimeInterval, received: TimeInterval) -> TimeInterval {
        gaps.removeAll { $0.received <= received - Self.memory }
        gaps.append((received, received - stamped))
        let behind = gaps.map { $0.gap + Self.drift * (received - $0.received) }.min() ?? 0
        return stamped + max(behind, 0)
    }
}
