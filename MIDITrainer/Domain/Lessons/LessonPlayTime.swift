import Foundation

/// His keys gathered into runs of playing. A key less than `rest` after the one before stays in the run; a longer
/// gap ends it and is not counted. A run belongs to what he was on: the section playing, or free play.
nonisolated struct PlayedRuns {
    static let rest = 4.0

    struct Run: Equatable, Sendable {
        let id: String
        let targetId: String
        let start: Date
        var end: Date

        var seconds: Double { end.timeIntervalSince(start) }
    }

    private(set) var current: Run?
    private let makeId: () -> String

    init(makeId: @escaping () -> String = { UUID().uuidString }) {
        self.makeId = makeId
    }

    /// A key struck at `time` while he is on `targetId`. Returns the run it ended, if it ended one.
    mutating func key(at time: Date, on targetId: String) -> Run? {
        guard var run = current, time.timeIntervalSince(run.end) < Self.rest else {
            defer { current = Run(id: makeId(), targetId: targetId, start: time, end: time) }
            return current
        }
        run.end = max(run.end, time)
        guard run.targetId != targetId else {
            current = run
            return nil
        }
        current = Run(id: makeId(), targetId: targetId, start: time, end: time)
        return run
    }

    /// Ends the run once he has rested long enough at `now` that the next key would start another.
    mutating func end(restingAt now: Date) -> Run? {
        guard let run = current, now.timeIntervalSince(run.end) >= Self.rest else { return nil }
        current = nil
        return run
    }

    mutating func end() -> Run? {
        defer { current = nil }
        return current
    }
}

/// The time he has spent on a lesson: played, in all, for each section and on each night, and with it open.
nonisolated struct LessonPlayTime: Equatable {
    /// Keys played while no section is playing.
    static let freePlay = "free-play"
    /// A night runs until this many hours past midnight, so playing on past twelve stays on the same night.
    private static let nightEndsHour = 4

    struct Stretch: Equatable {
        let targetId: String
        let kind: LessonStretch.Target
        let start: Date
        let seconds: Double
    }

    struct Night: Equatable, Identifiable {
        let day: Date
        var played = 0.0
        var open = 0.0

        var id: Date { day }
    }

    private(set) var played = 0.0
    private(set) var open = 0.0
    private(set) var byTarget: [String: Double] = [:]
    private(set) var nights: [Night] = []

    init(_ stretches: [Stretch], calendar: Calendar = .current) {
        var nights: [Date: Night] = [:]
        for stretch in stretches {
            let day = Self.night(of: stretch.start, calendar: calendar)
            var night = nights[day] ?? Night(day: day)
            switch stretch.kind {
            case .played:
                played += stretch.seconds
                byTarget[stretch.targetId, default: 0] += stretch.seconds
                night.played += stretch.seconds
            case .open:
                open += stretch.seconds
                night.open += stretch.seconds
            case .section, .timer:
                continue
            }
            nights[day] = night
        }
        self.nights = nights.values.sorted { $0.day < $1.day }
    }

    init(results: [LessonResult], calendar: Calendar = .current) {
        self.init(results.compactMap(Stretch.init), calendar: calendar)
    }

    var playedNights: Int { nights.filter { $0.played > 0 }.count }

    func played(onNightOf date: Date, calendar: Calendar = .current) -> Double {
        let day = Self.night(of: date, calendar: calendar)
        return nights.first { $0.day == day }?.played ?? 0
    }

    static func night(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date.addingTimeInterval(-Double(nightEndsHour) * 3600))
    }
}

extension LessonPlayTime.Stretch {
    nonisolated init?(_ result: LessonResult) {
        guard let stretch = result.stretch else { return nil }
        self.init(targetId: result.targetId, kind: stretch.targetKind, start: result.at, seconds: stretch.seconds)
    }
}
