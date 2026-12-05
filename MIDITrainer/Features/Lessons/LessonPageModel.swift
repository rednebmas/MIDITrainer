import Combine
import SwiftUI

/// One open lesson: the page he is on, what is playing, and the panels over the page.
final class LessonPageModel: ObservableObject {
    struct PassedCard: Equatable {
        let section: LessonSection
        let next: LessonSection?
        let passes: Int
        let tempo: Int
        let typicalMs: Double?
        let seconds: Double
        var covered: Int? = nil
        var voicing: String? = nil
    }

    static let tempoStep = 2
    /// The strip at each side of the page that turns it, as a share of the page's width.
    static let edge = 120.0 / 1024
    private static let celebrationSeconds = 3.2

    let pages: LessonPages
    let book: LessonBook
    let player: SectionPlayer
    let metronome: LessonMetronome
    let chat: LessonChat?
    let chimes: LessonChimePlayer
    let settingsStore: SettingsStore
    let pencil: LessonPencil
    /// Who this page is in the audio log, so each click and lesson key there says which open page it came from.
    let name: String

    @Published var page = 1
    @Published var showsControls = false
    @Published var showsMetronome = false
    @Published var showsTime = false
    @Published var popover: LessonSection?
    @Published var selection: BarSelection?
    @Published private(set) var card: PassedCard?
    @Published private(set) var celebrating: String?
    @Published private(set) var offer: EasierOffer?
    /// The streak the pass that just ended reached, when it is one to mark.
    @Published private(set) var streak: CleanStreak.Mark?
    @Published private(set) var hasKeyboard = false
    var focus: LessonSection?
    let steps = PassthroughSubject<Int, Never>()
    /// How many times the width of the screen the page is laid out at: 1 until he pinches it.
    @Published var zoom = 1.0
    let pinch = LessonPinch()
    /// A pinch ended: the point of the page it was about, as fractions of the page, how far his fingers
    /// carried it across the screen, and the zoom it began at.
    let zooms = PassthroughSubject<(anchor: CGPoint, travel: CGSize, from: Double), Never>()
    /// How far down the page he has scrolled, as a share of its height, once the page has come to rest.
    var top = 0.0
    let scrolls = PassthroughSubject<Double, Never>()

    /// The times through since he pressed play, each judged on the hands he played, which an easier way is offered on.
    private var tries: [EasierOffer.Try] = []
    @Published private(set) var cleanPasses = CleanStreak()
    private var keepsTempo = false
    /// On screen, between `arrive` and `leave`. A page that was left answers no key, even while something
    /// still holds it.
    private(set) var isOpen = false
    var dragOrigin: (section: LessonSection, bar: Int)?
    private var celebration: Task<Void, Never>?
    var subscriptions: Set<AnyCancellable> = []
    #if DEBUG
    var demo: LessonDemo?
    lazy var gaze = LessonGaze(model: self)
    #endif

    init(
        pages: LessonPages, book: LessonBook, player: SectionPlayer, metronome: LessonMetronome,
        chat: LessonChat?, chimes: LessonChimePlayer = .shared, settingsStore: SettingsStore, pencil: LessonPencil = LessonPencil(),
        connectedInputs: AnyPublisher<[MIDIEndpoint], Never>, notes: AnyPublisher<TimedNote, Never>,
        keys: AnyPublisher<LessonKey, Never>, name: String = "lesson page"
    ) {
        self.pages = pages
        self.book = book
        self.player = player
        self.metronome = metronome
        self.chat = chat
        self.chimes = chimes
        self.settingsStore = settingsStore
        self.pencil = pencil
        self.name = name
        AudioLog.shared.note("\(name) created")
        openAtPlace()
        observe(connectedInputs)
        keepPlace()
        keys.sink { [weak self] in self?.pressed($0) }.store(in: &subscriptions)
        notes.sink { [weak self] in self?.heard($0) }.store(in: &subscriptions)
    }

    deinit {
        AudioLog.shared.note("\(name) released")
    }

    /// The lesson as he has it, each section in the voicing he picked.
    var lesson: LessonBundle { book.shown }

    var runningSection: LessonSection? { player.run?.section }

    /// Where a section's button stands on `page`: beside its bars on repeat when some are there, else at its anchor.
    func anchor(of section: LessonSection, onPage page: Int) -> LessonAnchor {
        selection?.anchor(of: section, onPage: page) ?? section.anchor
    }

    func sections(onPage page: Int) -> [LessonSection] {
        lesson.sections.filter { anchor(of: $0, onPage: page).page == page }
    }

    func timers(onPage page: Int) -> [LessonTimer] {
        lesson.timers.filter { $0.anchor.page == page }
    }

    // MARK: Playing

    func press(_ section: LessonSection) {
        if runningSection?.id == section.id { stop() } else { play(section) }
    }

    /// Plays the section as he has it now, whatever copy of it the caller held.
    func play(_ given: LessonSection) {
        let section = lesson.section(given.id) ?? given
        stop()
        closeCard()
        focus = section
        popover = nil
        countFromHere()
        keepsTempo = false
        let bars = selection?.sectionId == section.id ? selection : nil
        player.start(
            section, tempo: book.tempo(of: section), clickOn: book.clickOn(of: section), selection: bars,
            covered: book.covered(of: section), playAlong: playsAlong(section), timing: book.timing(of: section)
        )
        book.start(section.id, kind: .section)
        page = (bars?.bars(of: section).first ?? section.bars.first)?.page ?? section.anchor.page
    }

    /// The play key: stops whatever plays, else starts the bars on repeat, else the section he last played.
    func togglePlaying() {
        guard runningSection == nil, !metronome.isFreeRunning, let section = selectedSection ?? focus else {
            return toggleMetronomeAlone()
        }
        play(section)
    }

    func stop() {
        guard let section = runningSection else { return }
        player.stop()
        book.stop(section.id)
        offer = nil
    }

    func arrive() {
        if !isOpen { AudioLog.shared.note("\(name) opened") }
        isOpen = true
        book.openLesson()
        pencil.exchange()
        #if DEBUG
        gaze.resume()
        #endif
    }

    /// The app went to the background: nothing plays, and the lesson is no longer open.
    func pause() {
        AudioLog.shared.note("\(name) went to the background")
        stop()
        book.closeLesson()
        pencil.exchange()
        #if DEBUG
        gaze.suspend()
        #endif
    }

    func leave() {
        noteLeaving()
        isOpen = false
        stop()
        metronome.stop()
        book.stopEverything()
        pencil.exchange()
        #if DEBUG
        gaze.suspend()
        #endif
    }

    private func heard(_ key: TimedNote) {
        guard isOpen else { return }
        let struck = Date(timeIntervalSinceNow: key.time - HostClock.now())
        book.played(at: struck, on: runningSection?.id ?? LessonPlayTime.freePlay)
    }

    /// A section whose setting, other than its tempo, changed while it plays starts again, and the panel he
    /// changed it in stays open.
    func restartIfPlaying(_ section: LessonSection) {
        guard runningSection?.id == section.id else { return }
        let panel = popover
        play(section)
        popover = panel
    }

    /// A section whose tempo changed while it plays goes on from the beat it is on: nothing starts again,
    /// and the click only comes closer together or further apart. What is counted at one tempo is counted
    /// from here: the clean passes in a row, and the times he fell short.
    func retimeIfPlaying(_ section: LessonSection) {
        guard runningSection?.id == section.id else { return }
        player.retime(to: book.tempo(of: section))
        countFromHere()
        offer = nil
    }

    private func countFromHere() {
        tries = []
        cleanPasses = CleanStreak()
        streak = nil
    }

    // MARK: Passing

    /// Bars on repeat and a time through he left are kept and count for nothing. One he left is no pass at
    /// all, so it leaves the streak as it was. Either is still a time through he fell short in. The streak and
    /// the easier way weigh it on the hands he played; what is kept asks for the whole page.
    private func took(_ finished: SectionPlayer.Finished) {
        let (run, leftAtBar) = (finished.run, finished.pass.leftAtBar)
        let pass = finished.kept(click: click(of: run))
        let tried = finished.tried(click: pass.metronome)
        if leftAtBar == nil { mark(cleanPasses.take(tried, goal: settingsStore.lessons.streakGoal), in: run) }
        if let tried { tries.append(tried) }
        if let partial = PartialPass(pass, bars: run.selection, leftAtBar: leftAtBar) {
            book.record(partial, for: run.section)
        } else {
            count(pass, from: finished)
        }
        offerEasier(at: run.tempo)
    }

    /// While the run goes on, falling short twice in a row offers an easier way, unless he turned the offer away.
    private func offerEasier(at tempo: Int) {
        guard !keepsTempo, runningSection != nil else { return }
        offer = EasierOffer(recent: tries, tempo: tempo)
    }

    /// A section's dots: its clean passes, or while its bars repeat, the clean passes in a row toward the streak he set.
    func dots(of section: LessonSection) -> SectionProgress {
        let progress = book.progress(of: section)
        guard let run = player.run, run.section.id == section.id, run.selection != nil else { return progress }
        let goal = settingsStore.lessons.streakGoal
        return cleanPasses.dots(goal: goal > 0 ? goal : progress.needed)
    }

    /// A streak that has reached the number he set gets the chime and a toast.
    private func mark(_ streak: Int?, in run: SectionPlayer.Run) {
        self.streak = streak.map {
            CleanStreak.Mark(count: $0, name: run.selection?.label ?? run.section.name, bars: run.selection)
        }
        if streak != nil { chimes.play(LessonChime(playing: run.notes, of: run.section)) }
    }

    /// A pass through the whole section is kept and fills a dot.
    private func count(_ pass: LessonPass, from finished: SectionPlayer.Finished) {
        let run = finished.run
        let hadPassed = book.progress(of: run.section).isPassed
        book.record(pass, for: run.section)
        if !hadPassed, book.progress(of: run.section).isPassed {
            celebrate(run.section, tempo: run.tempo, green: Set(finished.pass.verdict.green))
        }
    }

    /// How the click is set for a run played to it.
    private func click(of run: SectionPlayer.Run) -> LessonPass.Click? {
        guard run.clickOn else { return nil }
        let click = settingsStore.lessons.metronome
        return LessonPass.Click(
            sound: metronome.soundsOverMIDI ? .midi : .speaker,
            mutedBeats: click.mutedBeats(forBeats: Int(run.section.beatsPerBar.rounded())),
            clicksPerBeat: click.clicksPerBeat, test: click.test
        )
    }

    private func celebrate(_ section: LessonSection, tempo: Int, green: Set<String>) {
        player.stop(leaving: false)
        book.stop(section.id)
        player.light(green)
        offer = nil
        let (covered, voicing) = (book.covered(of: section), book.voicing(of: section))
        let clean = book.passes(of: section).filter { $0.isClean(at: tempo, covered: covered, voicing: voicing) }
        card = PassedCard(
            section: section, next: lesson.section(after: section.id), passes: section.requirement.cleanPasses,
            tempo: tempo, typicalMs: ClickDistance.median(clean.compactMap(\.offMs)), seconds: book.seconds(on: section.id),
            covered: covered, voicing: voicing
        )
        celebrating = section.id
        celebration = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.celebrationSeconds))
            guard !Task.isCancelled else { return }
            self?.endCelebration()
        }
    }

    private func endCelebration() {
        celebrating = nil
        player.light([])
    }

    func closeCard() {
        celebration?.cancel()
        card = nil
        endCelebration()
    }

    /// The One clicking again or the lower tempo, and the bars start again. One hand alone has nothing to take.
    func takeOffer() {
        guard let offer, let section = runningSection else { return }
        switch offer.way {
        case .clickTheOne: clickTheOne()
        case .slower(let tempo): book.set(tempo: tempo, for: section)
        case .oneHand: return
        }
        play(section)
    }

    func keepTempo() {
        keepsTempo = true
        offer = nil
    }

    private func pressed(_ key: LessonKey) {
        AudioLog.shared.note("\(name) \(isOpen ? "took" : "was left and ignored") the \(key) key")
        guard isOpen else { return }
        switch key {
        case .faster: shiftTempo(by: Self.tempoStep)
        case .slower: shiftTempo(by: -Self.tempoStep)
        case .play: togglePlaying()
        }
    }

    private func observe(_ connectedInputs: AnyPublisher<[MIDIEndpoint], Never>) {
        for child in [book.objectWillChange, player.objectWillChange, metronome.objectWillChange, settingsStore.objectWillChange] {
            child.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &subscriptions)
        }
        chat?.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &subscriptions)
        player.finished.sink { [weak self] in self?.took($0) }.store(in: &subscriptions)
        player.$musicPage.compactMap { $0 }.removeDuplicates()
            .sink { [weak self] in self?.page = $0 }
            .store(in: &subscriptions)
        connectedInputs.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.hasKeyboard = !$0.isEmpty }
            .store(in: &subscriptions)
    }
}
