import Foundation

/// Follows him through a section with the click off, where nothing but the order of the keys says where a time
/// through begins and ends. A pass is finished when he reaches the last written notes, and a run he abandons to
/// start over is dropped without being counted.
nonisolated struct OrderedPassTracker {
    private static let restartPatience = 6
    private static let openingNotes = 3

    private let firstKeys: Set<Int>
    private let lastNotes: Set<String>
    /// The opening notes that, played again with none skipped, show he has gone back to the top.
    private let opening: Set<String>
    private(set) var played: [Int] = []
    private var restart: [Int]?

    init(targets: [LessonNote]) {
        let firstBeat = targets.map(\.beat).min()
        let lastBeat = targets.filter { !$0.grace }.map(\.beat).max()
        firstKeys = Set(targets.filter { $0.beat == firstBeat }.map(\.midi))
        lastNotes = Set(targets.filter { $0.beat == lastBeat && !$0.grace }.map(\.id))
        opening = Set(targets.prefix(Self.openingNotes).map(\.id))
    }

    /// Takes one key. Returns the keys of a pass when this key shows it to be over.
    mutating func strike(_ midi: Int, green: ([Int]) -> Set<String>) -> [Int]? {
        let before = green(played)
        let after = green(played + [midi])
        if isEnding(before), after.count == before.count {
            defer { begin(with: [midi]) }
            return played
        }
        played.append(midi)
        if !lastNotes.isEmpty, lastNotes.isSubset(of: after) {
            defer { begin(with: []) }
            return played
        }
        followRestart(midi, advanced: after.count > before.count, hasProgress: !before.isEmpty, green: green)
        return nil
    }

    /// The pass he was finishing when the run was stopped, if he had reached its last notes.
    func finishing(green: ([Int]) -> Set<String>) -> [Int]? {
        isEnding(green(played)) ? played : nil
    }

    private func isEnding(_ green: Set<String>) -> Bool {
        !green.isDisjoint(with: lastNotes)
    }

    private mutating func begin(with keys: [Int]) {
        played = keys
        restart = nil
    }

    private mutating func followRestart(_ midi: Int, advanced: Bool, hasProgress: Bool, green: ([Int]) -> Set<String>) {
        guard var fresh = restart else {
            if !advanced, hasProgress, firstKeys.contains(midi) { restart = [midi] }
            return
        }
        fresh.append(midi)
        if opening.isSubset(of: green(fresh)) {
            begin(with: fresh)
        } else {
            restart = fresh.count < Self.restartPatience ? fresh : nil
        }
    }
}
