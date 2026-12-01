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
    }

    static let tempoStep = 2
    /// The strip at each side of the page that turns it, as a share of the page's width.
    static let edge = 120.0 / 1024
    private static let celebrationSeconds = 3.2

    let lesson: LessonBundle
    let pages: LessonPages
    let book: LessonBook
    let player: SectionPlayer
    let metronome: LessonMetronome
    let chat: LessonChat?
    let settingsStore: SettingsStore

    @Published var page = 1
    @Published var showsControls = false
    @Published var showsMetronome = false
    @Published var showsTime = false
    @Published var popover: LessonSection?
    @Published var selection: BarSelection?
    @Published private(set) var card: PassedCard?
    @Published private(set) var celebrating: String?
    @Published private(set) var offer: SlowerTempoOffer?
    @Published private(set) var hasKeyboard = false
    var focus: LessonSection?
    let steps = PassthroughSubject<Int, Never>()

    private var runPasses: [LessonPass] = []
    private var keepsTempo = false
    var dragOrigin: (section: LessonSection, bar: Int)?
    private var celebration: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = []
    #if DEBUG
    var demo: LessonDemo?
    #endif

    init(
        lesson: LessonBundle, pages: LessonPages, book: LessonBook, player: SectionPlayer, metronome: LessonMetronome,
        chat: LessonChat?, settingsStore: SettingsStore, connectedInputs: AnyPublisher<[MIDIEndpoint], Never>,
        notes: AnyPublisher<TimedNote, Never>, tempoKeys: AnyPublisher<Int, Never>
    ) {
        self.lesson = lesson
        self.pages = pages
        self.book = book
        self.player = player
        self.metronome = metronome
        self.chat = chat
        self.settingsStore = settingsStore
        focus = lesson.sections.first
        observe(connectedInputs)
        tempoKeys.sink { [weak self] in self?.shiftTempo(by: $0 * Self.tempoStep) }.store(in: &subscriptions)
        notes.sink { [weak self] in self?.heard($0) }.store(in: &subscriptions)
    }

    var runningSection: LessonSection? { player.run?.section }

    func sections(onPage page: Int) -> [LessonSection] {
        lesson.sections.filter { $0.anchor.page == page }
    }

    func timers(onPage page: Int) -> [LessonTimer] {
        lesson.timers.filter { $0.anchor.page == page }
    }

    // MARK: Playing

    func press(_ section: LessonSection) {
        if runningSection?.id == section.id { stop() } else { play(section) }
    }

    func play(_ section: LessonSection) {
        stop()
        closeCard()
        focus = section
        popover = nil
        runPasses = []
        keepsTempo = false
        let bars = selection?.sectionId == section.id ? selection : nil
        player.start(
            section, tempo: book.tempo(of: section), clickOn: book.clickOn(of: section), selection: bars,
            covered: book.covered(of: section)
        )
        book.start(section.id, kind: .section)
        page = (bars?.bars(of: section).first ?? section.bars.first)?.page ?? section.anchor.page
    }

    func stop() {
        guard let section = runningSection else { return }
        player.stop()
        book.stop(section.id)
        offer = nil
    }

    func arrive() {
        book.openLesson()
    }

    /// The app went to the background: nothing plays, and the lesson is no longer open.
    func pause() {
        stop()
        book.closeLesson()
    }

    func leave() {
        stop()
        metronome.stop()
        book.stopEverything()
    }

    private func heard(_ key: TimedNote) {
        let struck = Date(timeIntervalSinceNow: key.time - HostClock.now())
        book.played(at: struck, on: runningSection?.id ?? LessonPlayTime.freePlay)
    }

    /// A section whose setting changed while it plays starts again, and the panel he changed it in stays open.
    func restartIfPlaying(_ section: LessonSection) {
        guard runningSection?.id == section.id else { return }
        let panel = popover
        play(section)
        popover = panel
    }

    // MARK: Passing

    private func took(_ finished: SectionPlayer.Finished) {
        let run = finished.run
        guard run.selection == nil else { return }
        let pass = pass(from: finished)
        let hadPassed = book.progress(of: run.section).isPassed
        book.record(pass, for: run.section)
        runPasses.append(pass)
        if !hadPassed, book.progress(of: run.section).isPassed {
            celebrate(run.section, tempo: run.tempo, green: Set(finished.pass.verdict.green))
        } else if !keepsTempo, runningSection != nil {
            offer = SlowerTempoOffer(recent: runPasses, tempo: run.tempo)
        }
    }

    private func pass(from finished: SectionPlayer.Finished) -> LessonPass {
        let (run, verdict) = (finished.run, finished.pass.verdict)
        let distance = ClickDistance(take: finished.pass.take, green: verdict.green)
        let click = settingsStore.lessons.metronome
        return LessonPass(
            tempo: run.tempo, clickOn: run.clickOn, share: verdict.share,
            clean: verdict.share >= run.section.requirement.share,
            offMs: distance?.typicalMs, leadMs: distance?.leadMs, missedBars: verdict.missedBars,
            metronome: run.clickOn ? LessonPass.Click(
                sound: metronome.soundsOverMIDI ? .midi : .speaker,
                mutedBeats: click.mutedBeats(forBeats: Int(run.section.beatsPerBar.rounded())),
                clicksPerBeat: click.clicksPerBeat, test: click.test
            ) : nil,
            covered: run.beatsCovered
        )
    }

    private func celebrate(_ section: LessonSection, tempo: Int, green: Set<String>) {
        player.stop()
        book.stop(section.id)
        player.light(green)
        offer = nil
        let covered = book.covered(of: section)
        let clean = book.passes(of: section).filter { $0.isClean(at: tempo, covered: covered) }
        card = PassedCard(
            section: section, next: lesson.section(after: section.id), passes: section.requirement.cleanPasses,
            tempo: tempo, typicalMs: ClickDistance.median(clean.compactMap(\.offMs)), seconds: book.seconds(on: section.id),
            covered: covered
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

    func acceptSlower() {
        guard let offer, let section = runningSection else { return }
        book.set(tempo: offer.slower, for: section)
        play(section)
    }

    func keepTempo() {
        keepsTempo = true
        offer = nil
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
