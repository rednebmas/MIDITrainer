import Combine
import Foundation

/// Plays one section: count-in, click, and listening, pass after pass until it is stopped. Play always listens.
final class SectionPlayer: ObservableObject {
    struct Finished {
        let run: Run
        let pass: JudgedPass
    }

    /// A Bluetooth key press reaches the app a few milliseconds after it was struck, even placed by the keyboard's clock.
    private static let inputDelay = 0.004
    private static let tickSeconds = 0.05

    @Published private(set) var run: Run?
    @Published private(set) var green: Set<String> = []
    /// The bar the music has reached, for scrolling the page to its line while he plays.
    @Published private(set) var musicBar: LessonBar?
    /// The page to show while he plays, which is turned to a little before the music reaches it.
    @Published private(set) var musicPage: Int?
    /// The beats covered now, in a section that has him read ahead: he must have read them already.
    @Published private(set) var covered: [LessonColumn] = []
    /// His timing on each note of the run that shows it. It stays after the run ends, for him to read, until
    /// another run starts.
    @Published private(set) var timed: TimedNotes?
    let finished = PassthroughSubject<Finished, Never>()
    /// The grid of the run now playing to the click.
    var loop: LessonLoop? { (judge as? TimedJudge)?.loop }

    private let notes: AnyPublisher<TimedNote, Never>
    private let metronome: SectionClick
    private let accompanist: RunAccompanist
    private let verifier: (LessonSection) -> LessonVerifier
    private let pageTurnLead: () -> Double
    private let clock: () -> TimeInterval
    private var judge: RunJudge?
    private var listening: Set<AnyCancellable> = []

    init(
        notes: AnyPublisher<TimedNote, Never>, metronome: SectionClick, keyboard: SectionKeyboard? = nil,
        verifier: @escaping (LessonSection) -> LessonVerifier, pageTurnLead: @escaping () -> Double = { 1 },
        clock: @escaping () -> TimeInterval = HostClock.now
    ) {
        self.notes = notes
        self.metronome = metronome
        accompanist = RunAccompanist(keyboard)
        self.verifier = verifier
        self.pageTurnLead = pageTurnLead
        self.clock = clock
    }

    /// With `playAlong` the keyboard plays the notes of the run for him to hear, on the grid of the click:
    /// with the click off there is no beat to play them on, and none to hold his `timing` to.
    func start(
        _ section: LessonSection, tempo: Int, clickOn: Bool, selection: BarSelection?, covered: Int? = nil, playAlong: Bool = false,
        timing: Bool = false
    ) {
        stop()
        let run = Run(
            section: section, tempo: tempo, clickOn: clickOn, selection: selection, beatsCovered: covered,
            playAlong: playAlong && clickOn, showsTiming: timing && clickOn
        )
        let take = LessonTake(
            tempo: Double(tempo), clickOn: clickOn, window: section.timingWindow, beatsPerBar: section.beatsPerBar,
            params: section.verifier.params, notes: run.notes, bars: run.bars, played: []
        )
        judge = clickOn ? timedJudge(take, run) : OrderedJudge(take: take, verifier: verifier(section))
        timed = run.showsTiming ? TimedNotes(section: section, notes: run.notes) : nil
        self.run = run
        listen()
        tick()
    }

    /// Stops the run. A pass whose last notes were already down is still reported, after the run has ended, and
    /// so is a time through he was partway into, as one he left. When the app ends the run itself, he is not
    /// `leaving` anything.
    func stop(leaving: Bool = true) {
        guard let run else { return }
        let ended = (judge?.finish(at: clock()) ?? []).filter { leaving || $0.leftAtBar == nil }
        listening = []
        metronome.stop()
        accompanist.stop()
        judge = nil
        self.run = nil
        musicBar = nil
        musicPage = nil
        covered = []
        green = []
        report(ended, of: run)
    }

    /// Another tempo while the section plays: the click and the music go on from the beat they are on, and
    /// only the beats after it are closer together or further apart. A time through he was partway into is
    /// reported as one he left, at the tempo he played it at.
    func retime(to tempo: Int) {
        guard let old = run, old.tempo != tempo else { return }
        let ended = judge?.retime(to: Double(tempo), at: clock()) ?? []
        run?.tempo = tempo
        if let loop {
            metronome.retime(loop)
            accompanist.retime(loop)
        }
        report(ended, of: old)
        follow()
    }

    /// Lights notes with nothing playing: the pass that met the requirement, for as long as it is celebrated.
    func light(_ notes: Set<String>) {
        if run == nil { green = notes }
    }

    func tick() {
        guard let run, let ended = judge?.advance(to: clock()) else { return }
        report(ended, of: run)
        follow()
    }

    /// While the keyboard plays the notes, the music has come in without him, so the loop does not wait for him.
    private func timedJudge(_ take: LessonTake, _ run: Run) -> RunJudge {
        let loop = LessonLoop(
            tempo: take.tempo, beatsPerBar: take.beatsPerBar, firstBeat: take.bars.first?.beat ?? 0,
            length: max(take.bars.map(\.beats).reduce(0, +), take.beatsPerBar), startingAt: clock() + metronome.lead
        )
        metronome.play(loop)
        return TimedJudge(
            loop: loop, take: take, verifier: verifier(run.section), pageLeadBeats: pageTurnLead(), waits: !run.playAlong,
            showsTiming: run.showsTiming
        )
    }

    private func listen() {
        notes.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.strike($0) }
            .store(in: &listening)
        Timer.publish(every: Self.tickSeconds, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.tick() }
            .store(in: &listening)
    }

    private func strike(_ note: TimedNote) {
        guard let run, let ended = judge?.strike(Int(note.note), at: note.time - Self.inputDelay) else { return }
        report(ended, of: run)
        follow()
    }

    private func follow() {
        guard let judge, let run else { return }
        accompanist.follow(run, on: loop)
        let now = clock()
        let pass = judge.passNumber(at: now)
        keepTiming(judge.timings, isNewPass: run.pass != pass)
        if run.pass != pass { self.run?.pass = pass }
        if green != judge.green { green = judge.green }
        let bar = judge.bar(at: now)
        if musicBar != bar { musicBar = bar }
        let page = judge.page(at: now)
        if musicPage != page { musicPage = page }
        let covered = run.covered(atBeat: judge.beat(at: now))
        if self.covered != covered { self.covered = covered }
    }

    /// A new time through starts with no timing of its own, and the last one's stays until he plays over it.
    private func keepTiming(_ timings: [String: Double], isNewPass: Bool) {
        guard var kept = timed else { return }
        if isNewPass { kept.timing.before = kept.timing.now }
        kept.timing.now = timings
        if kept != timed { timed = kept }
    }

    private func report(_ ended: [JudgedPass], of run: Run) {
        for pass in ended {
            finished.send(Finished(run: run, pass: pass))
        }
    }
}
