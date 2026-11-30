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
    }

    static let tempoRange = 30...240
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
    @Published var popover: LessonSection?
    @Published private(set) var selection: BarSelection?
    @Published private(set) var card: PassedCard?
    @Published private(set) var celebrating: String?
    @Published private(set) var offer: SlowerTempoOffer?
    @Published private(set) var hasKeyboard = false
    private(set) var focus: LessonSection?

    private var runPasses: [LessonPass] = []
    private var keepsTempo = false
    private var dragOrigin: (section: LessonSection, bar: Int)?
    private var celebration: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = []
    #if DEBUG
    var demo: LessonDemo?
    #endif

    init(
        lesson: LessonBundle, pages: LessonPages, book: LessonBook, player: SectionPlayer, metronome: LessonMetronome,
        chat: LessonChat?, settingsStore: SettingsStore, connectedInputs: AnyPublisher<[MIDIEndpoint], Never>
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
        player.start(section, tempo: book.tempo(of: section), clickOn: book.clickOn(of: section), selection: bars)
        book.start(section.id, kind: .section)
        page = (bars?.bars(of: section).first ?? section.bars.first)?.page ?? section.anchor.page
    }

    func stop() {
        guard let section = runningSection else { return }
        player.stop()
        book.stop(section.id)
        offer = nil
    }

    func leave() {
        stop()
        metronome.stop()
        book.stopEverything()
    }

    private func restartIfPlaying(_ section: LessonSection) {
        if runningSection?.id == section.id { play(section) }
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
            ) : nil
        )
    }

    private func celebrate(_ section: LessonSection, tempo: Int, green: Set<String>) {
        player.stop()
        book.stop(section.id)
        player.light(green)
        offer = nil
        let clean = book.passes(of: section).filter { $0.clean && $0.tempo == tempo }
        card = PassedCard(
            section: section, next: lesson.section(after: section.id), passes: section.requirement.cleanPasses,
            tempo: tempo, typicalMs: ClickDistance.median(clean.compactMap(\.offMs)), seconds: book.seconds(on: section.id)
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

    // MARK: Tempo and click

    /// The section the tempo controls act on: the one whose popover is open, else the one playing, else the last one touched.
    var tuned: LessonSection? { popover ?? runningSection ?? focus }

    var tempo: Int {
        tuned.map(book.tempo(of:)) ?? settingsStore.lessons.metronome.freeTempo
    }

    func shiftTempo(by amount: Int) {
        let value = min(max(tempo + amount, Self.tempoRange.lowerBound), Self.tempoRange.upperBound)
        guard let section = tuned else {
            settingsStore.lessons.metronome.freeTempo = value
            return
        }
        book.set(tempo: value, for: section)
        restartIfPlaying(section)
        metronome.retune()
    }

    func toggleClick(of section: LessonSection) {
        book.set(clickOn: !book.clickOn(of: section), for: section)
        restartIfPlaying(section)
    }

    func openMetronome() {
        focus = tuned
        popover = nil
        showsMetronome = true
    }

    // MARK: Pages

    func turn(by pages: Int) {
        page = min(max(page + pages, 1), lesson.pages.count)
        popover = nil
    }

    func tapped(atX x: Double) {
        if x < Self.edge {
            turn(by: -1)
        } else if x > 1 - Self.edge {
            turn(by: 1)
        } else {
            showsControls.toggle()
            popover = nil
        }
    }

    // MARK: Bars on repeat

    /// A drag across the music begins. Returns false when it did not start on a bar.
    func beginSelection(atX x: Double, y: Double) -> Bool {
        guard let found = bar(atX: x, y: y) else { return false }
        dragOrigin = found
        selection = BarSelection(sectionId: found.section.id, from: found.bar, to: found.bar)
        return true
    }

    func extendSelection(toX x: Double, y: Double) {
        guard let origin = dragOrigin, let bar = nearestBar(of: origin.section, toX: x, y: y) else { return }
        selection = BarSelection(sectionId: origin.section.id, from: origin.bar, to: bar.number)
    }

    func endSelection() {
        guard let origin = dragOrigin else { return }
        dragOrigin = nil
        focus = origin.section
        restartIfPlaying(origin.section)
    }

    func clearSelection() {
        let section = selection.flatMap { lesson.section($0.sectionId) }
        selection = nil
        if let section { restartIfPlaying(section) }
    }

    var selectedSection: LessonSection? {
        selection.flatMap { lesson.section($0.sectionId) }
    }

    /// The bar under a point. Sections can share bars, so the one playing or last touched is preferred.
    private func bar(atX x: Double, y: Double) -> (section: LessonSection, bar: Int)? {
        let preferred = [runningSection, focus].compactMap { $0 } + lesson.sections
        for section in preferred {
            if let bar = section.bars.first(where: { $0.page == page && $0.rect.contains(x: x, y: y) }) {
                return (section, bar.number)
            }
        }
        return nil
    }

    private func nearestBar(of section: LessonSection, toX x: Double, y: Double) -> LessonBar? {
        let onPage = section.bars.filter { $0.page == page }
        let line = onPage.min { abs($0.rect.y + $0.rect.height / 2 - y) < abs($1.rect.y + $1.rect.height / 2 - y) }?.rect.y
        return onPage.filter { $0.rect.y == line }.min {
            abs(min(max(x, $0.rect.x), $0.rect.maxX) - x) < abs(min(max(x, $1.rect.x), $1.rect.maxX) - x)
        }
    }

    // MARK: Ask Claude

    var questionContext: LessonQuestion.Context {
        var context = LessonQuestion.Context(lesson: lesson, page: page)
        if let selection, let section = selectedSection { context.bars = (section, selection) }
        if let last = book.results.last(where: { $0.kind == .pass }), let pass = last.pass, let section = lesson.section(last.targetId) {
            context.lastPass = (section, pass)
        }
        return context
    }

    var suggestedQuestions: [String] {
        let missed = questionContext.lastPass?.pass.missedBars.first.map { "Why didn't bar \($0) count?" }
        let bars = selection.map { "Help me with \($0.label)" }
        return Array(([missed, bars].compactMap { $0 } + ["Write this in another key", "More like this tomorrow"]).prefix(3))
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
