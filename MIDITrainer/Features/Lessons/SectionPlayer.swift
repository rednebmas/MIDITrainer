import Combine
import Foundation

/// The click a section is played to.
protocol SectionClick: AnyObject {
    /// How long before a run's first click the click must be started.
    var lead: TimeInterval { get }
    func play(_ loop: LessonLoop)
    /// The loop the click is playing has moved to another beat of the bar.
    func move(to loop: LessonLoop)
    func stop()
}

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
    let finished = PassthroughSubject<Finished, Never>()
    /// The grid of the run now playing to the click.
    var loop: LessonLoop? { (judge as? TimedJudge)?.loop }

    private let notes: AnyPublisher<TimedNote, Never>
    private let metronome: SectionClick
    private let verifier: (LessonSection) -> LessonVerifier
    private let pageTurnLead: () -> Double
    private let clock: () -> TimeInterval
    private var judge: RunJudge?
    private var listening: Set<AnyCancellable> = []

    init(
        notes: AnyPublisher<TimedNote, Never>, metronome: SectionClick,
        verifier: @escaping (LessonSection) -> LessonVerifier, pageTurnLead: @escaping () -> Double = { 1 },
        clock: @escaping () -> TimeInterval = HostClock.now
    ) {
        self.notes = notes
        self.metronome = metronome
        self.verifier = verifier
        self.pageTurnLead = pageTurnLead
        self.clock = clock
    }

    func start(_ section: LessonSection, tempo: Int, clickOn: Bool, selection: BarSelection?, covered: Int? = nil) {
        stop()
        let run = Run(section: section, tempo: tempo, clickOn: clickOn, selection: selection, beatsCovered: covered)
        let take = LessonTake(
            tempo: Double(tempo), clickOn: clickOn, window: section.timingWindow, beatsPerBar: section.beatsPerBar,
            params: section.verifier.params, notes: run.notes, bars: run.bars, played: []
        )
        judge = clickOn ? timedJudge(take, section) : OrderedJudge(take: take, verifier: verifier(section))
        self.run = run
        listen()
        tick()
    }

    /// Stops the run. A pass whose last notes were already down is still reported, after the run has ended.
    func stop() {
        guard let run else { return }
        let ended = judge?.finish(at: clock()) ?? []
        listening = []
        metronome.stop()
        judge = nil
        self.run = nil
        musicBar = nil
        musicPage = nil
        covered = []
        green = []
        for pass in ended {
            finished.send(Finished(run: run, pass: pass))
        }
    }

    /// Lights notes with nothing playing: the pass that met the requirement, for as long as it is celebrated.
    func light(_ notes: Set<String>) {
        if run == nil { green = notes }
    }

    func tick() {
        guard run != nil, let ended = judge?.advance(to: clock()) else { return }
        report(ended)
        follow()
    }

    private func timedJudge(_ take: LessonTake, _ section: LessonSection) -> RunJudge {
        let loop = LessonLoop(
            tempo: take.tempo, beatsPerBar: take.beatsPerBar, firstBeat: take.bars.first?.beat ?? 0,
            length: max(take.bars.map(\.beats).reduce(0, +), take.beatsPerBar), startingAt: clock() + metronome.lead
        )
        metronome.play(loop)
        return TimedJudge(loop: loop, take: take, verifier: verifier(section), pageLeadBeats: pageTurnLead())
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
        let before = loop
        guard run != nil, let ended = judge?.strike(Int(note.note), at: note.time - Self.inputDelay) else { return }
        moveClick(from: before)
        report(ended)
        follow()
    }

    /// The click's One is the music's: when he starts again on another beat of the bar, the click goes with him.
    private func moveClick(from before: LessonLoop?) {
        guard let before, let loop, !loop.sharesBarLines(with: before) else { return }
        metronome.move(to: loop)
    }

    private func follow() {
        guard let judge, run != nil else { return }
        let now = clock()
        let pass = judge.passNumber(at: now)
        if run?.pass != pass { run?.pass = pass }
        if green != judge.green { green = judge.green }
        let bar = judge.bar(at: now)
        if musicBar != bar { musicBar = bar }
        let page = judge.page(at: now)
        if musicPage != page { musicPage = page }
        let covered = run?.covered(atBeat: judge.beat(at: now)) ?? []
        if self.covered != covered { self.covered = covered }
    }

    private func report(_ ended: [JudgedPass]) {
        guard let run else { return }
        for pass in ended {
            finished.send(Finished(run: run, pass: pass))
        }
    }
}
