import Foundation

/// The dots under a play button: clean passes at the tempo he is on now, in the voicing he has picked and, where
/// he reads ahead, with as many beats covered as he has set. Other passes stay in the history but fill no dots, so
/// raising the tempo, covering another beat or picking another voicing empties them.
nonisolated struct SectionProgress: Equatable, Sendable {
    let needed: Int
    let done: Int

    init(passes: [LessonPass], tempo: Int, covered: Int? = nil, voicing: String? = nil, requirement: LessonSection.Requirement) {
        needed = requirement.cleanPasses
        done = passes.count { $0.isClean(at: tempo, covered: covered, voicing: voicing) }
    }

    init(needed: Int, done: Int) {
        self.needed = needed
        self.done = done
    }

    var isPassed: Bool { done >= needed }
    var filled: Int { min(done, needed) }
}

nonisolated extension LessonPass {
    /// Whether this pass counts toward passing at `tempo` with `covered` beats covered, in `voicing`. Only a pass
    /// played to the click counts: with it off nothing held his notes to the tempo.
    func isClean(at tempo: Int, covered: Int?, voicing: String? = nil) -> Bool {
        clean && clickOn && self.tempo == tempo && self.covered == covered && self.voicing == voicing
    }
}
