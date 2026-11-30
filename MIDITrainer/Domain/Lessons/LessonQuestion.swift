import Foundation

/// A message from the "Ask Claude" box, as it is filed on Switchboard for the piano coach in the brain
/// project. `/piano` at the top is what sends it to the coach.
nonisolated struct LessonQuestion: Encodable, Equatable, Sendable {
    struct Context: Equatable, Sendable {
        let lesson: LessonBundle
        let page: Int
        var bars: (section: LessonSection, selection: BarSelection)?
        var lastPass: (section: LessonSection, pass: LessonPass)?

        static func == (lhs: Context, rhs: Context) -> Bool {
            lhs.lines == rhs.lines
        }

        var lines: [String] {
            var lines = ["Lesson: \(lesson.date) \"\(lesson.title)\", page \(page) of \(lesson.pages.count)"]
            if let bars {
                lines.append("Highlighted: \(bars.selection.label) of \"\(bars.section.name)\" (\(bars.section.id))")
            }
            if let lastPass {
                lines.append("Last pass: \"\(lastPass.section.name)\" (\(lastPass.section.id)) \(Self.describe(lastPass.pass))")
            }
            return lines
        }

        private static func describe(_ pass: LessonPass) -> String {
            let missed = pass.missedBars.isEmpty ? "no bars missed" : "bars missed: " + pass.missedBars.map(String.init).joined(separator: ", ")
            let click = pass.clickOn ? "click on" : "click off"
            return "at \(pass.tempo), \(click), \(Int((pass.share * 100).rounded()))% counted, \(missed)"
        }
    }

    static let sender = "Piano lesson"

    let text: String
    let images: [String] = []
    let from = LessonQuestion.sender

    init?(_ message: String, context: Context, appInfo: String) {
        let asked = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { return nil }
        let header = ["/piano A message from the lesson page in MIDI Trainer."] + context.lines
        text = [header.joined(separator: "\n"), asked, appInfo].joined(separator: "\n\n")
    }
}
