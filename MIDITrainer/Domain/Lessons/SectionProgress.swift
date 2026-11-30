import Foundation

/// The dots under a play button: clean passes at the tempo he is on now. Passes at other tempos stay in the
/// history but fill no dots, so raising the tempo empties them.
nonisolated struct SectionProgress: Equatable, Sendable {
    let needed: Int
    let done: Int

    init(passes: [LessonPass], tempo: Int, requirement: LessonSection.Requirement) {
        needed = requirement.cleanPasses
        done = passes.count { $0.clean && $0.tempo == tempo }
    }

    var isPassed: Bool { done >= needed }
    var filled: Int { min(done, needed) }
}
