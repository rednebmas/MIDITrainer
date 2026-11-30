#if DEBUG
import Combine
import Foundation

/// Plays a lesson's sections by itself, for checking the Lessons tab where nobody can play: the Simulator, or
/// the iPad with no one at the piano. Launch with `LESSON_DEMO=clean` (every note in time) or `sloppy` (it
/// misses a bar, so passes fall short). `LESSON_DEMO_PLAY=<section id>` presses play once the lesson opens,
/// and `LESSON_DEMO_MUTE=1` keeps the click silent while everything else runs.
final class LessonDemo {
    private enum Style: String {
        case clean
        case sloppy
    }

    static var mutesClick: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO_MUTE"] != nil }

    private static let untimedGap = 0.25
    private static let graceLeadBeats = 0.15
    private static let missedBar = 2

    private let style: Style
    private let keyboard: CoreMIDIAdapter
    private let demoKeyboard = DemoKeyboard()
    private weak var model: LessonPageModel?
    private var playing: Task<Void, Never>?
    private var subscription: AnyCancellable?

    static func ifRequested(for model: LessonPageModel, keyboard: CoreMIDIAdapter) -> LessonDemo? {
        let environment = ProcessInfo.processInfo.environment
        guard let style = environment["LESSON_DEMO"].flatMap(Style.init(rawValue:)) else { return nil }
        let demo = LessonDemo(style: style, model: model, keyboard: keyboard)
        if let section = environment["LESSON_DEMO_PLAY"].flatMap({ model.lesson.section($0) }) { demo.press(section) }
        return demo
    }

    private init(style: Style, model: LessonPageModel, keyboard: CoreMIDIAdapter) {
        self.style = style
        self.model = model
        self.keyboard = keyboard
        subscription = model.player.$run
            .map { $0.map { "\($0.section.id) \($0.tempo) \($0.clickOn) \(String(describing: $0.selection))" } }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.runChanged() }
    }

    private func press(_ section: LessonSection) {
        Task { [weak model] in
            try? await Task.sleep(for: .seconds(1.5))
            model?.play(section)
        }
    }

    private func runChanged() {
        playing?.cancel()
        guard let player = model?.player, let run = player.run else { return }
        demoKeyboard.connect(to: keyboard)
        let notes = (run.selection?.notes(of: run.section) ?? run.section.notes).filter(\.isTarget).filter(isPlayed)
        let loop = player.loop
        playing = Task { [weak self] in
            if let loop { await self?.play(notes, on: loop) } else { await self?.playInOrder(notes) }
        }
    }

    private func isPlayed(_ note: LessonNote) -> Bool {
        style == .clean || note.bar != Self.missedBar
    }

    private func play(_ notes: [LessonNote], on loop: LessonLoop) async {
        for pass in 0... {
            for (index, note) in notes.enumerated() {
                let beat = Double(pass) * loop.length + note.beat - loop.firstBeat - (note.grace ? Self.graceLeadBeats : 0)
                let time = loop.time(ofLoopBeat: beat) + Double(index % 5 - 2) * 0.008
                try? await Task.sleep(for: .seconds(max(time - HostClock.now() - 0.02, 0)))
                guard !Task.isCancelled else { return }
                strike(note, at: time)
            }
        }
    }

    private func playInOrder(_ notes: [LessonNote]) async {
        while !Task.isCancelled {
            for note in notes {
                try? await Task.sleep(for: .seconds(Self.untimedGap))
                guard !Task.isCancelled else { return }
                strike(note, at: HostClock.now())
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func strike(_ note: LessonNote, at time: TimeInterval) {
        let key = UInt8(clamping: note.midi)
        demoKeyboard.send([0x90, key, 80], at: HostClock.ticks(seconds: time))
        Task { [demoKeyboard] in
            try? await Task.sleep(for: .seconds(0.1))
            demoKeyboard.send([0x80, key, 0])
        }
    }
}
#endif
