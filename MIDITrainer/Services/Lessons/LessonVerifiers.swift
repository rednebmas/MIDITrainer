import Foundation

/// Picks what checks a section: one of the verifiers written into the app, or the script its lesson carries.
nonisolated enum LessonVerifiers {
    /// Marks nothing, for a section whose verifier this build of the app cannot run.
    struct None: LessonVerifier {
        func verify(_ take: LessonTake) -> LessonVerdict { .nothing }
    }

    static func verifier(for section: LessonSection, script: (String) -> String?) -> LessonVerifier {
        if let path = section.verifier.script {
            return script(path).flatMap(ScriptVerifier.init(source:)) ?? None()
        }
        return section.verifier.id == WrittenNotesVerifier.id ? WrittenNotesVerifier() : None()
    }
}
