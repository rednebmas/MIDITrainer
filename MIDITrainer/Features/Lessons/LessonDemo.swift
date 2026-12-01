#if DEBUG
import Combine
import Foundation

/// Plays a lesson's sections by itself, for checking the Lessons tab where nobody can play: the Simulator, or
/// the iPad with no one at the piano. Launch with `LESSON_DEMO=clean` (every note in time), `sloppy` (it
/// misses a bar, so passes fall short), `late` (it comes in two bars after the count-in ends) or `midbar`
/// (a beat after that, on beat 2 of the click's bar).
/// `LESSON_DEMO_PLAY=<section id>` presses play once the lesson opens, `LESSON_DEMO_MUTE=1` keeps the
/// click and the streak chime silent while everything else runs, and `LESSON_DEMO_KEYS=21,21,23` presses those keys a second
/// apart once the lesson has opened, for checking the lesson keys.
///
/// What the demo plays is not Sam's playing, so none of it may reach his records: its passes go to a scratch
/// database that is never uploaded, and on a real device its keys are handed straight to the app instead of
/// coming through CoreMIDI, where MIDI capture would record them as his. `LESSON_DEMO_KEEP=1` keeps and
/// uploads the passes after all, for checking results against a local Memory Flash with a test account.
final class LessonDemo {
    private enum Style: String {
        case clean
        case sloppy
        case late
        case midbar
    }

    static var mutesClick: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO_MUTE"] != nil }
    static var isRequested: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO"] != nil }
    static var keepsResults: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO_KEEP"] != nil }

    /// Where a demo's passes are kept: a database of its own, thrown away with the temporary folder.
    static func scratchHistory() -> LessonHistoryRepository? {
        guard isRequested, !keepsResults else { return nil }
        return (try? Database(path: NSTemporaryDirectory() + "lesson-demo-\(UUID().uuidString).sqlite")).map(LessonHistoryRepository.init)
    }

    private static let untimedGap = 0.25
    #if targetEnvironment(simulator)
    /// A CoreMIDI packet carries its own time, so the demo keyboard's can be sent a little early.
    private static let sendAhead = 0.02
    #else
    private static let sendAhead = 0.0
    #endif
    private static let graceLeadBeats = 0.15
    private static let missedBar = 2
    private static let lateBars = 2
    private static let keysDelay = 4.0

    private let style: Style
    private let keyboard: CoreMIDIAdapter
    #if targetEnvironment(simulator)
    private let demoKeyboard = DemoKeyboard()
    #endif
    private weak var model: LessonPageModel?
    private var playing: Task<Void, Never>?
    private var subscription: AnyCancellable?

    static func ifRequested(for model: LessonPageModel, keyboard: CoreMIDIAdapter) -> LessonDemo? {
        let environment = ProcessInfo.processInfo.environment
        guard let style = environment["LESSON_DEMO"].flatMap(Style.init(rawValue:)) else { return nil }
        let demo = LessonDemo(style: style, model: model, keyboard: keyboard)
        if let section = environment["LESSON_DEMO_PLAY"].flatMap({ model.lesson.section($0) }) { demo.press(section) }
        demo.press(keys: (environment["LESSON_DEMO_KEYS"] ?? "").split(separator: ",").compactMap { UInt8($0) })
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

    private func press(keys: [UInt8]) {
        guard !keys.isEmpty else { return }
        connect()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.keysDelay))
            for key in keys {
                self?.strike(key, at: HostClock.now())
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func connect() {
        #if targetEnvironment(simulator)
        demoKeyboard.connect(to: keyboard)
        #endif
    }

    private func runChanged() {
        playing?.cancel()
        guard let player = model?.player, let run = player.run else { return }
        connect()
        let notes = run.notes.filter(\.isTarget).filter(isPlayed)
        let loop = player.loop.map { $0.delayed(byBeats: lateBeats(on: $0)) }
        playing = Task { [weak self] in
            if let loop { await self?.play(notes, on: loop) } else { await self?.playInOrder(notes) }
        }
    }

    /// How long after the count-in ends the demo comes in.
    private func lateBeats(on loop: LessonLoop) -> Double {
        switch style {
        case .clean, .sloppy: 0
        case .late: Double(Self.lateBars) * loop.beatsPerBar
        case .midbar: Double(Self.lateBars) * loop.beatsPerBar + 1
        }
    }

    private func isPlayed(_ note: LessonNote) -> Bool {
        style != .sloppy || note.bar != Self.missedBar
    }

    private func play(_ notes: [LessonNote], on loop: LessonLoop) async {
        for pass in 0... {
            for (index, note) in notes.enumerated() {
                let beat = Double(pass) * loop.length + note.beat - loop.firstBeat - (note.grace ? Self.graceLeadBeats : 0)
                let time = loop.time(ofLoopBeat: beat) + Double(index % 5 - 2) * 0.008
                try? await Task.sleep(for: .seconds(max(time - HostClock.now() - Self.sendAhead, 0)))
                guard !Task.isCancelled else { return }
                strike(UInt8(clamping: note.midi), at: time)
            }
        }
    }

    private func playInOrder(_ notes: [LessonNote]) async {
        while !Task.isCancelled {
            for note in notes {
                try? await Task.sleep(for: .seconds(Self.untimedGap))
                guard !Task.isCancelled else { return }
                strike(UInt8(clamping: note.midi), at: HostClock.now())
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func strike(_ key: UInt8, at time: TimeInterval) {
        #if targetEnvironment(simulator)
        demoKeyboard.send([0x90, key, 80], at: HostClock.ticks(seconds: time))
        Task { [demoKeyboard] in
            try? await Task.sleep(for: .seconds(0.1))
            demoKeyboard.send([0x80, key, 0])
        }
        #else
        keyboard.injectNoteEvent(.noteOn(noteNumber: key, velocity: 80))
        keyboard.injectNoteEvent(.noteOff(noteNumber: key))
        #endif
    }
}
#endif
