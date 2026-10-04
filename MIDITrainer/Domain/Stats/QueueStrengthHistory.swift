import Foundation

struct DailyQueueStrengthPoint: Identifiable, Equatable {
    let day: Date
    let averageClearance: Double?
    let activeCount: Int

    var id: Date { day }
}

/// Folds the clearance event log into a per-practice-day series of queue
/// strength (average clearance across queued melodies + queue size), using
/// the 4am practice-day rollover.
enum QueueStrengthHistory {
    static func dailyPoints(
        events: [MistakeClearanceEvent],
        calendar: Calendar = .current
    ) -> [DailyQueueStrengthPoint] {
        var clearanceByMember: [String: Int] = [:]
        var points: [DailyQueueStrengthPoint] = []
        var openDay: String?

        func snapshot(day: String) {
            guard let date = PracticeDay.date(fromIdentifier: day, calendar: calendar) else { return }
            let clearances = clearanceByMember.values
            points.append(DailyQueueStrengthPoint(
                day: date,
                averageClearance: clearances.isEmpty
                    ? nil
                    : Double(clearances.reduce(0, +)) / Double(clearances.count),
                activeCount: clearances.count
            ))
        }

        for event in events.sorted(by: { $0.at < $1.at }) {
            let day = PracticeDay.identifier(for: event.at, calendar: calendar)
            if let previous = openDay, previous != day {
                snapshot(day: previous)
            }
            openDay = day

            switch event.kind {
            case .queued, .pass, .fail:
                clearanceByMember[event.memberKey] = event.clearanceAfter
            case .removed:
                clearanceByMember[event.memberKey] = nil
            }
        }

        if let openDay {
            snapshot(day: openDay)
        }
        return points
    }
}
