import Foundation

/// In-memory fragment queue backed by FragmentQueueRepository.
///
/// Fragments are deduplicated by identity (same degree transition = same
/// skill): re-extracting an existing identity for the same parent resets its
/// streak instead of inserting, and ask results apply to every row sharing
/// the asked fragment's identity so the user never grinds one interval twice.
final class AdaptiveFragmentQueue {
    private let repository: FragmentQueueRepository
    private let octaveMatters: () -> Bool
    private let resetSiblingsOnMiss: () -> Bool
    private(set) var fragments: [QueuedFragment] = []

    init(
        repository: FragmentQueueRepository,
        octaveMatters: @escaping () -> Bool,
        resetSiblingsOnMiss: @escaping () -> Bool = { false }
    ) {
        self.repository = repository
        self.octaveMatters = octaveMatters
        self.resetSiblingsOnMiss = resetSiblingsOnMiss
        reload()
    }

    func reload() {
        fragments = (try? repository.loadAll()) ?? []
    }

    /// A random due fragment rather than the first, so sibling variations
    /// (original interval, target up, target down) can't be memorized by the
    /// fixed order in which they're asked.
    var dueFragment: QueuedFragment? {
        fragments.filter { $0.isDue }.randomElement()
    }

    func fragment(id: Int64) -> QueuedFragment? {
        fragments.first { $0.id == id }
    }

    func fragmentCount(forParent parentId: Int64) -> Int {
        fragments.lazy.filter { $0.parentMistakeId == parentId }.count
    }

    /// Queues extracted fragments, deduplicating against existing rows for the
    /// same parent. Returns the ids backing each extracted fragment.
    func enqueue(_ extracted: [ExtractedFragment], parentMistakeId: Int64?, sourceName: String?) -> [Int64] {
        var ids: [Int64] = []
        for fragment in extracted {
            let identity = fragment.identity(octaveMatters: octaveMatters())
            if let index = fragments.firstIndex(where: {
                $0.parentMistakeId == parentMistakeId && $0.identity(octaveMatters: octaveMatters()) == identity
            }) {
                fragments[index].consecutiveCorrect = 0
                fragments[index].totalFailures += 1
                persist(fragments[index])
                ids.append(fragments[index].id)
            } else if let row = try? repository.insert(fragment, parentMistakeId: parentMistakeId, sourceName: sourceName) {
                fragments.append(row)
                ids.append(row.id)
            }
        }
        return ids
    }

    /// Applies a drill result to all rows sharing the asked fragment's
    /// identity. Returns parents whose last open fragment just cleared.
    func recordResult(fragmentId: Int64, passed: Bool) -> [Int64] {
        guard let asked = fragment(id: fragmentId) else { return [] }
        let identity = asked.identity(octaveMatters: octaveMatters())
        var clearedParents: Set<Int64> = []
        var remaining: [QueuedFragment] = []

        for var row in fragments {
            guard row.identity(octaveMatters: octaveMatters()) == identity else {
                remaining.append(row)
                continue
            }
            row.questionsSinceAsked = 0
            if passed {
                row.consecutiveCorrect += 1
                if row.consecutiveCorrect >= AdaptiveTuning.clearStreak {
                    try? repository.delete(id: row.id)
                    if let parent = row.parentMistakeId {
                        clearedParents.insert(parent)
                    }
                    continue
                }
            } else {
                row.consecutiveCorrect = 0
                row.totalFailures += 1
            }
            persist(row)
            remaining.append(row)
        }

        fragments = remaining
        if !passed, resetSiblingsOnMiss() {
            resetSiblings(of: asked)
        }
        return clearedParents.filter { fragmentCount(forParent: $0) == 0 }
    }

    /// A miss on one variation wipes the streaks of the other variations that
    /// share its anchor note (original interval, target up, target down), so
    /// the whole group must be re-proven together.
    private func resetSiblings(of asked: QueuedFragment) {
        let askedIdentity = asked.identity(octaveMatters: octaveMatters())
        for index in fragments.indices {
            let row = fragments[index]
            guard row.parentMistakeId == asked.parentMistakeId,
                  row.fromDegree == asked.fromDegree,
                  row.fromOctave == asked.fromOctave,
                  row.identity(octaveMatters: octaveMatters()) != askedIdentity,
                  row.consecutiveCorrect > 0 else { continue }
            fragments[index].consecutiveCorrect = 0
            persist(fragments[index])
        }
    }

    func incrementCounters(excluding excludedId: Int64? = nil) {
        try? repository.incrementAllCounters(excluding: excludedId)
        for index in fragments.indices where fragments[index].id != excludedId {
            fragments[index].questionsSinceAsked += 1
        }
    }

    /// Removes a fragment that can no longer be rendered (e.g. out of MIDI range).
    func remove(id: Int64) {
        try? repository.delete(id: id)
        fragments.removeAll { $0.id == id }
    }

    func clear() {
        try? repository.deleteAll()
        fragments = []
    }

    private func persist(_ row: QueuedFragment) {
        try? repository.update(
            id: row.id,
            consecutiveCorrect: row.consecutiveCorrect,
            questionsSinceAsked: row.questionsSinceAsked,
            totalFailures: row.totalFailures
        )
    }
}
