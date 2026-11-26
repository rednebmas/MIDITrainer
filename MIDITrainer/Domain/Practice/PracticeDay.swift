import Foundation

/// Practice days roll over at 4am local time rather than midnight, so a
/// late-night session counts toward the day it began.
nonisolated enum PracticeDay {
    static let rolloverHour = 4

    /// Midnight of the calendar day that owns the practice day containing `date`
    /// (before 4am, that's the previous calendar day). Wall-clock based so DST
    /// transitions inside the midnight-4am window can't shift the day.
    private static func calendarDay(containing date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        guard calendar.component(.hour, from: date) < rolloverHour else { return day }
        return calendar.date(byAdding: .day, value: -1, to: day) ?? day
    }

    static func startOfCurrentPracticeDay(now: Date = Date(), calendar: Calendar = .current) -> Date {
        let day = calendarDay(containing: now, calendar: calendar)
        return calendar.date(bySettingHour: rolloverHour, minute: 0, second: 0, of: day)
            ?? day.addingTimeInterval(TimeInterval(rolloverHour * 3600))
    }

    /// Stable "yyyy-MM-dd" identity of the practice day containing `date`.
    static func identifier(for date: Date = Date(), calendar: Calendar = .current) -> String {
        format(calendar.dateComponents([.year, .month, .day], from: calendarDay(containing: date, calendar: calendar)))
    }

    /// Whole practice days from `earlier` to `later` (negative if reversed),
    /// nil if either identifier is malformed.
    static func daysBetween(_ earlier: String, _ later: String, calendar: Calendar = .current) -> Int? {
        guard let from = date(fromIdentifier: earlier, calendar: calendar),
              let to = date(fromIdentifier: later, calendar: calendar) else { return nil }
        return calendar.dateComponents([.day], from: from, to: to).day
    }

    /// Length of the consecutive run of played practice days ending today
    /// (if today was played) or yesterday.
    static func streak(playedDays: Set<String>, now: Date = Date(), calendar: Calendar = .current) -> Int {
        var current = identifier(for: now, calendar: calendar)
        if !playedDays.contains(current) {
            guard let yesterday = previousIdentifier(of: current, calendar: calendar) else { return 0 }
            current = yesterday
        }
        var count = 0
        while playedDays.contains(current) {
            count += 1
            guard let previous = previousIdentifier(of: current, calendar: calendar) else { break }
            current = previous
        }
        return count
    }

    private static func previousIdentifier(of identifier: String, calendar: Calendar) -> String? {
        guard let day = date(fromIdentifier: identifier, calendar: calendar),
              let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
        return format(calendar.dateComponents([.year, .month, .day], from: previous))
    }

    static func date(fromIdentifier identifier: String, calendar: Calendar = .current) -> Date? {
        let parts = identifier.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func format(_ components: DateComponents) -> String {
        String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }
}
