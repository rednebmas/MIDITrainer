#if DEBUG
import Combine
import Foundation

/// Plays a lesson's sections by itself, for checking the Lessons tab where nobody can play: the Simulator, or
/// the iPad with no one at the piano. Launch with `LESSON_DEMO=clean` (every note in time), `sloppy` (it
/// misses a bar, so passes fall short), `left` (the left hand alone: only the lowest staff), `left-sloppy` (the
/// left hand alone, missing a bar), `late` (it comes in two bars after the count-in ends), `again` (it plays
/// the first bar, leaves that run and starts again from the top) or `listen` (it plays nothing, for hearing
/// what the app plays on the keyboard by itself).
/// `LESSON_DEMO_PLAY=<section id>` presses play once the lesson opens (see `LessonDemoPress` for what can go
/// with it), `LESSON_DEMO_MUTE=1` keeps the click and the streak chime silent while everything else runs, and
/// `LESSON_DEMO_KEYS=21,21,23` presses those keys a second apart once the lesson has opened, for checking the
/// lesson keys. `LESSON_DEMO_PINCH` zooms the page (see `LessonDemoPinch`), with this player or without it.
/// `LESSON_DEMO_HEAR=1` has the Simulator's keyboard take what the app sends and keep it (`DemoKeyboard.heard`).
/// `LESSON_DEMO_STRIKES` gives it keys to play in place of the written notes (see `LessonDemoStrikes`), and
/// `LESSON_DEMO_TAKES` ends the run after so many times through (see `LessonDemoTakes`).
///
/// What the demo plays is not Sam's playing, so none of it may reach his records: its passes go to a scratch
/// database that is never uploaded, and on a real device its keys are handed straight to the app instead of
/// coming through CoreMIDI, where MIDI capture would record them as his. `LESSON_DEMO_KEEP=1` keeps and
/// uploads the passes after all, for checking results against a local Memory Flash with a test account.
final class LessonDemo {
    private enum Style: String {
        case clean
        case sloppy
        case left
        case leftSloppy = "left-sloppy"
        case late
        case again
        case listen
    }

    static var mutesClick: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO_MUTE"] != nil }
    static var isRequested: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO"] != nil }
    static var keepsResults: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO_KEEP"] != nil }
    private static var hearsTheApp: Bool { ProcessInfo.processInfo.environment["LESSON_DEMO_HEAR"] != nil }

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
    private static let missedBar = 2
    private static let lateBars = 2
    /// To the click, `again` sits a bar out after the first and starts again where the third bar is. That is
    /// only heard as the start where the third bar does not open as the first does.
    private static let againBars = 2
    private static let keysDelay = 4.0

    private let style: Style
    private let strikes: LessonDemoStrikes?
    private let keyboard: CoreMIDIAdapter
    #if targetEnvironment(simulator)
    private let demoKeyboard = DemoKeyboard()
    #endif
    private weak var model: LessonPageModel?
    private var playing: Task<Void, Never>?
    private var subscription: AnyCancellable?
    private var takes: AnyCancellable?
    /// The run it is playing, whatever its tempo.
    private var runName: String?

    static func ifRequested(for model: LessonPageModel, keyboard: CoreMIDIAdapter) -> LessonDemo? {
        let environment = ProcessInfo.processInfo.environment
        LessonDemoPinch(environment)?.make(on: model)
        guard let style = environment["LESSON_DEMO"].flatMap(Style.init(rawValue:)) else { return nil }
        let demo = LessonDemo(style: style, strikes: LessonDemoStrikes(environment), model: model, keyboard: keyboard)
        demo.takes = LessonDemoTakes(environment)?.watch(model)
        LessonDemoPress(environment, lesson: model.lesson)?.make(on: model)
        demo.press(keys: (environment["LESSON_DEMO_KEYS"] ?? "").split(separator: ",").compactMap { UInt8($0) })
        return demo
    }

    private init(style: Style, strikes: LessonDemoStrikes?, model: LessonPageModel, keyboard: CoreMIDIAdapter) {
        self.style = style
        self.strikes = strikes
        self.model = model
        self.keyboard = keyboard
        subscription = model.player.$run
            .map { $0.map { "\($0.section.id) \($0.tempo) \($0.clickOn) \(String(describing: $0.selection))" } }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.runChanged() }
        if Self.hearsTheApp { connect() }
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
        if Self.hearsTheApp { demoKeyboard.hear(from: keyboard) }
        #endif
    }

    private func runChanged() {
        let name = model?.player.run.map { "\($0.section.id) \($0.clickOn) \(String(describing: $0.selection))" }
        let goesOn = name != nil && name == runName
        runName = name
        if goesOn { return tempoChanged() }
        playing?.cancel()
        guard let player = model?.player, let run = player.run else { return }
        connect()
        let notes = notes(of: run)
        let firstBar = style == .again ? notes.filter { $0.bar == run.bars.first?.number } : []
        playing = Task { [weak self] in
            if let loop = player.loop {
                await self?.play(notes, after: firstBar, on: loop)
            } else {
                await self?.playInOrder(firstBar, once: true)
                await self?.playInOrder(notes)
            }
        }
    }

    /// The run goes on at another tempo. To the click it plays on from the beat the music is on, and with
    /// the click off it has no tempo to follow.
    private func tempoChanged() {
        guard let player = model?.player, let run = player.run, let loop = player.loop else { return }
        playing?.cancel()
        let notes = notes(of: run)
        playing = Task { [weak self] in
            await self?.play(notes, on: loop, passes: 0..., fromBeat: loop.loopBeat(at: HostClock.now()))
        }
    }

    private func notes(of run: SectionPlayer.Run) -> [LessonNote] {
        let written = strikes?.notes(in: run.bars) ?? run.notes.filter(\.isTarget)
        return written.filter { isPlayed($0, lowestStaff: written.map(\.staff).max()) }
    }

    private func isPlayed(_ note: LessonNote, lowestStaff: Int?) -> Bool {
        switch style {
        case .sloppy: note.bar != Self.missedBar
        case .left: note.staff == lowestStaff
        case .leftSloppy: note.staff == lowestStaff && note.bar != Self.missedBar
        case .listen: false
        default: true
        }
    }

    /// Plays to the click: `firstBar` once where it is written, when there is a run to leave, then everything
    /// over and over from where this style comes in.
    private func play(_ notes: [LessonNote], after firstBar: [LessonNote], on loop: LessonLoop) async {
        await play(firstBar, on: loop, passes: 0..<1)
        let wait = [Style.late: Self.lateBars, .again: Self.againBars][style] ?? 0
        await play(notes, on: loop.delayed(byBars: wait), passes: 0...)
    }

    private func play(
        _ notes: [LessonNote], on loop: LessonLoop, passes: some Sequence<Int>, fromBeat: Double = -.infinity
    ) async {
        guard !notes.isEmpty else { return }
        for pass in passes {
            for (index, note) in notes.enumerated() {
                let before = Double(pass) * loop.length - loop.firstBeat
                guard before + note.beat >= fromBeat else { continue }
                let time = loop.time(ofLoopBeat: before + note.strikeBeat) + Double(index % 5 - 2) * 0.008
                try? await Task.sleep(for: .seconds(max(time - HostClock.now() - Self.sendAhead, 0)))
                guard !Task.isCancelled else { return }
                strike(UInt8(clamping: note.midi), at: time)
            }
        }
    }

    private func playInOrder(_ notes: [LessonNote], once: Bool = false) async {
        repeat {
            for note in notes {
                try? await Task.sleep(for: .seconds(Self.untimedGap))
                guard !Task.isCancelled else { return }
                strike(UInt8(clamping: note.midi), at: HostClock.now())
            }
            if !once { try? await Task.sleep(for: .seconds(1)) }
        } while !once && !Task.isCancelled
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
