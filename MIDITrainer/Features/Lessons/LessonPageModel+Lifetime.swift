import Foundation

/// What the audio log says about each open page. On 2026-12-03 a page he had left was still held, and the play
/// key started its click beside the page he was on; these lines say which page did what and what kept it.
extension LessonPageModel {
    private static let releaseWait = 10.0

    func noteLeaving() {
        AudioLog.shared.note("\(name) left (\(state))")
        guard isOpen else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseWait) { [weak self] in
            guard let self, !isOpen else { return }
            AudioLog.shared.note("\(name) is still held \(Int(Self.releaseWait)) s after it was left (\(state))")
        }
    }

    private var state: String {
        let parts: [String?] = [
            "page \(page)",
            runningSection.map { "playing \($0.id)" },
            metronome.isFreeRunning ? "click by itself" : nil,
            showsControls ? "controls shown" : nil,
            showsMetronome ? "metronome panel" : nil,
            showsTime ? "time panel" : nil,
            popover.map { "tempo panel of \($0.id)" },
            selection.map { "bars \($0.label) on repeat" },
            chat?.sent != nil ? "sent to Claude" : nil,
            chat?.text.isEmpty == false ? "typing to Claude" : nil,
        ]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}
