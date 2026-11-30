import Foundation
import JavaScriptCore

/// Runs a verifier script that came with a lesson. The script is handed the take and nothing else: no part of
/// the app is exposed to it.
nonisolated final class ScriptVerifier: LessonVerifier {
    private let context: JSContext
    private let run: JSValue

    init?(source: String) {
        guard let context = JSContext() else { return nil }
        context.evaluateScript(source)
        guard let run = context.evaluateScript("(function (take) { return JSON.stringify(verify(JSON.parse(take))); })"),
              context.exception == nil, !run.isUndefined else { return nil }
        self.context = context
        self.run = run
    }

    func verify(_ take: LessonTake) -> LessonVerdict {
        guard let data = try? JSONEncoder().encode(take), let json = String(data: data, encoding: .utf8),
              let answer = run.call(withArguments: [json]), context.exception == nil, answer.isString,
              let verdict = try? JSONDecoder().decode(LessonVerdict.self, from: Data(answer.toString().utf8)) else {
            context.exception = nil
            return .nothing
        }
        return verdict
    }
}
