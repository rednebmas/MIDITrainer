import Foundation

/// One-time reconstruction of the clearance event log from pre-existing
/// attempt history. Approximate: it replays the ladder per seed assuming the
/// historical default clearance unit, then reconciles the final rung of live
/// queue rows with their actual stored clearance.
nonisolated final class ClearanceEventBackfill {
    static let historicalUnit = QueuedMistake.initialClearanceDistance

    private let eventRepository: MistakeClearanceEventRepository
    private let statsRepository: StatsRepository
    private let mistakeQueueRepository: MistakeQueueRepository

    init(
        eventRepository: MistakeClearanceEventRepository,
        statsRepository: StatsRepository,
        mistakeQueueRepository: MistakeQueueRepository
    ) {
        self.eventRepository = eventRepository
        self.statsRepository = statsRepository
        self.mistakeQueueRepository = mistakeQueueRepository
    }

    func runIfNeeded() {
        guard (try? eventRepository.hasEvents()) == false else { return }
        guard let askings = try? statsRepository.allSeededAskings() else { return }
        let liveMistakes = (try? mistakeQueueRepository.loadAll()) ?? []
        var liveBySeed: [UInt64: QueuedMistake] = [:]
        for mistake in liveMistakes where liveBySeed[mistake.seed] == nil {
            liveBySeed[mistake.seed] = mistake
        }

        var events: [MistakeClearanceEvent] = []
        let askingsBySeed = Dictionary(grouping: askings, by: \.seed)
        for (seed, seedAskings) in askingsBySeed {
            events.append(contentsOf: replay(seed: seed, askings: seedAskings, live: liveBySeed[seed]))
        }
        for (seed, mistake) in liveBySeed where askingsBySeed[seed] == nil {
            events.append(event(kind: .queued, seed: seed, at: mistake.queuedAt,
                                clearanceAfter: mistake.currentClearance, mistakeId: mistake.id))
        }
        let ordered = events.enumerated()
            .sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }
            .map(\.element)
        try? eventRepository.record(ordered)
    }

    private func replay(seed: UInt64, askings: [CardAsking], live: QueuedMistake?) -> [MistakeClearanceEvent] {
        let unit = Self.historicalUnit
        var events: [MistakeClearanceEvent] = []
        var clearance: Int?

        for asking in askings {
            if let current = clearance {
                clearance = asking.wasCorrect
                    ? ClearanceLadder.passed(current: current, unit: unit)
                    : ClearanceLadder.failed(current: current, unit: unit)
                events.append(event(kind: asking.wasCorrect ? .pass : .fail, seed: seed,
                                    at: asking.askedAt, clearanceAfter: clearance, mistakeId: live?.id))
            } else if !asking.wasCorrect {
                clearance = unit
                events.append(event(kind: .queued, seed: seed,
                                    at: asking.askedAt, clearanceAfter: unit, mistakeId: live?.id))
            }
        }

        guard !events.isEmpty, let last = events.last else { return events }
        if let live {
            events[events.count - 1] = event(kind: last.kind, seed: seed, at: last.at,
                                             clearanceAfter: live.currentClearance, mistakeId: live.id)
        } else {
            events.append(event(kind: .removed, seed: seed, at: last.at, clearanceAfter: nil, mistakeId: nil))
        }
        return events
    }

    private func event(kind: MistakeClearanceEvent.Kind, seed: UInt64, at: Date,
                       clearanceAfter: Int?, mistakeId: Int64?) -> MistakeClearanceEvent {
        MistakeClearanceEvent(
            mistakeId: mistakeId,
            seed: seed,
            at: at,
            kind: kind,
            clearanceAfter: clearanceAfter,
            clearanceUnit: Self.historicalUnit,
            backfilled: true
        )
    }
}
