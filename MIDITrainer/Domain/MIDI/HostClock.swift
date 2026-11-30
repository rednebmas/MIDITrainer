import Foundation

/// The clock MIDI packets, audio and the metronome all share: `mach_absolute_time`, in seconds.
nonisolated enum HostClock {
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    static func now() -> TimeInterval {
        seconds(ticks: mach_absolute_time())
    }

    static func seconds(ticks: UInt64) -> TimeInterval {
        Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000
    }

    static func ticks(seconds: TimeInterval) -> UInt64 {
        UInt64(max(seconds, 0) * 1_000_000_000 * Double(timebase.denom) / Double(timebase.numer))
    }
}
