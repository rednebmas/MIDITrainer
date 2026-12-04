import Foundation

/// Follows him through a section with the click off, where nothing but the order of the keys says where a time
/// through begins and ends. A pass is finished when he reaches the last written notes of the hands he is playing, and a run he abandons to
/// start over is no pass: it is handed back as one he left.
nonisolated struct OrderedPassTracker {
    /// The keys of a time through that is over: a pass, or a run he left before its end.
    enum Ended: Equatable, Sendable {
        case pass([Int])
        case left([Int])

        var keys: [Int] {
            switch self {
            case .pass(let keys), .left(let keys): keys
            }
        }
    }

    private static let restartPatience = 6
    private static let openingNotes = 3

    private let targets: [LessonNote]
    private let firstKeys: Set<Int>
    /// The opening notes that, played again with none skipped, show he has gone back to the top.
    private let opening: Set<String>
    private(set) var played: [Int] = []
    private var restart: [Int]?

    init(targets: [LessonNote]) {
        self.targets = targets
        let firstBeat = targets.map(\.beat).min()
        firstKeys = Set(targets.filter { $0.beat == firstBeat }.map(\.midi))
        opening = Set(targets.prefix(Self.openingNotes).map(\.id))
    }

    /// Takes one key. Returns the time through this key shows to be over, if it shows one.
    mutating func strike(_ midi: Int, green: ([Int]) -> Set<String>) -> Ended? {
        let before = green(played)
        let after = green(played + [midi])
        if isEnding(before), after.count == before.count {
            defer { begin(with: [midi]) }
            return .pass(played)
        }
        played.append(midi)
        let lastNotes = lastNotes(green: after)
        if !lastNotes.isEmpty, lastNotes.isSubset(of: after) {
            defer { begin(with: []) }
            return .pass(played)
        }
        return followRestart(midi, advanced: after.count > before.count, hasProgress: !before.isEmpty, green: green).map(Ended.left)
    }

    /// What he was on when the run was stopped: the pass he was finishing, if he had reached its last notes,
    /// or the run he was partway through.
    func stopped(green: ([Int]) -> Set<String>) -> Ended? {
        if isEnding(green(played)) { return .pass(played) }
        return played.isEmpty ? nil : .left(played)
    }

    private func isEnding(_ green: Set<String>) -> Bool {
        !green.isDisjoint(with: lastNotes(green: green))
    }

    private func lastNotes(green: Set<String>) -> Set<String> {
        Set(targets.closing(green: green).map(\.id))
    }

    private mutating func begin(with keys: [Int]) {
        played = keys
        restart = nil
    }

    /// Returns the keys of the run he left, once the opening notes played again show he has gone back to the top.
    private mutating func followRestart(_ midi: Int, advanced: Bool, hasProgress: Bool, green: ([Int]) -> Set<String>) -> [Int]? {
        guard var fresh = restart else {
            if !advanced, hasProgress, firstKeys.contains(midi) { restart = [midi] }
            return nil
        }
        fresh.append(midi)
        guard opening.isSubset(of: green(fresh)) else {
            restart = fresh.count < Self.restartPatience ? fresh : nil
            return nil
        }
        defer { begin(with: fresh) }
        return Array(played.dropLast(fresh.count))
    }
}
