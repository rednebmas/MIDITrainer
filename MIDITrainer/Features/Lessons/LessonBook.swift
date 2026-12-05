import Combine
import UIKit

/// What he has done in one lesson: its passes, the tempo he left each section on, where he left the lesson, and
/// the time he has spent, played and open, including what is running now. Everything is kept on the device, and
/// the passes and the time are sent on to Memory Flash.
final class LessonBook: ObservableObject {
    struct Running: Equatable {
        let id: String
        let kind: LessonStretch.Target
        let startedAt: Date
    }

    private static let checkpointSeconds = 15.0
    /// The stretch of the lesson being open.
    static let openId = "lesson"

    /// The lesson as the coach engraved it, every section in the voicing its page shows.
    let lesson: LessonBundle
    /// The lesson as he has it, each section in the voicing he picked.
    @Published private(set) var shown: LessonBundle
    @Published private(set) var results: [LessonResult] = [] {
        didSet { sectionPasses = Self.passes(in: results) }
    }
    @Published private(set) var states: [String: LessonHistoryRepository.SectionState] = [:] {
        didSet { shown = lesson.voiced(voicing(of:)) }
    }
    @Published private(set) var running: [String: Running] = [:]

    private let history: LessonHistoryRepository
    private let sync: LessonResultsSync
    private let device: String
    private var checkpoints: AnyCancellable?
    private var runs = PlayedRuns()
    /// Each section's passes, read out of `results` when they change and not each time the page is drawn.
    private var sectionPasses: [String: [LessonPass]] = [:]

    init(lesson: LessonBundle, history: LessonHistoryRepository, sync: LessonResultsSync, device: String = UIDevice.current.name) {
        self.lesson = lesson
        shown = lesson
        self.history = history
        self.sync = sync
        self.device = device
        try? history.closeOpenStretches()
        reload()
        exchange()
        checkpoints = Timer.publish(every: Self.checkpointSeconds, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.checkpoint() }
    }

    /// Passes through the whole section, played to their end. Bars on repeat and runs he left are not among them.
    /// One kept before the section offered voicings was played in the page's own.
    func passes(of section: LessonSection) -> [LessonPass] {
        let passes = sectionPasses[section.id] ?? []
        guard let pageVoicing = section.voicingNames.first else { return passes }
        return passes.map { pass in
            var pass = pass
            pass.voicing = pass.voicing ?? pageVoicing
            return pass
        }
    }

    private static func passes(in results: [LessonResult]) -> [String: [LessonPass]] {
        Dictionary(grouping: results.filter { $0.kind == .pass }, by: \.targetId).mapValues { $0.compactMap(\.pass) }
    }

    func tempo(of section: LessonSection) -> Int {
        let tempo = states[section.id]?.tempo ?? passes(of: section).last?.tempo ?? section.tempo
        return min(max(tempo, LessonSection.tempos.lowerBound), LessonSection.tempos.upperBound)
    }

    func clickOn(of section: LessonSection) -> Bool {
        states[section.id]?.clickOn ?? true
    }

    /// The voicing he plays a section in: the one he picked, or the one its page shows. Nil when it offers one.
    func voicing(of section: LessonSection) -> String? {
        let names = section.voicingNames
        return states[section.id]?.voicing.flatMap { names.contains($0) ? $0 : nil } ?? names.first
    }

    /// How many beats are covered while he plays a section that has him read ahead: where he left the number,
    /// or where the lesson starts it. Nil for any other section.
    func covered(of section: LessonSection) -> Int? {
        guard section.readsAhead, let start = section.hide else { return nil }
        return section.coverable(states[section.id]?.covered ?? start)
    }

    /// Whether the keyboard plays a section's notes for him to hear: off until he switches it on.
    func playAlong(of section: LessonSection) -> Bool {
        states[section.id]?.playAlong ?? false
    }

    /// Whether his timing is drawn under a section's notes: as he switched it, or as the lesson starts it.
    /// Never where the page has no room for it.
    func timing(of section: LessonSection) -> Bool {
        section.offersTiming && (states[section.id]?.timing ?? section.timing ?? false)
    }

    func progress(of section: LessonSection) -> SectionProgress {
        SectionProgress(
            passes: passes(of: section), tempo: tempo(of: section), covered: covered(of: section), voicing: voicing(of: section),
            requirement: section.requirement
        )
    }

    func set(
        tempo: Int? = nil, clickOn: Bool? = nil, covered: Int? = nil, voicing: String? = nil, playAlong: Bool? = nil,
        timing: Bool? = nil, for section: LessonSection
    ) {
        let state = LessonHistoryRepository.SectionState(
            tempo: tempo ?? self.tempo(of: section), clickOn: clickOn ?? self.clickOn(of: section),
            covered: covered ?? states[section.id]?.covered, voicing: voicing ?? states[section.id]?.voicing,
            playAlong: playAlong ?? self.playAlong(of: section), timing: timing ?? states[section.id]?.timing
        )
        states[section.id] = state
        try? history.setState(state, lessonId: lesson.id, sectionId: section.id)
    }

    /// Where he left the lesson, or its first page.
    var place: LessonPlace {
        ((try? history.place(lessonId: lesson.id)) ?? LessonPlace()).fitted(to: lesson)
    }

    func keep(_ place: LessonPlace) {
        try? history.setPlace(place, lessonId: lesson.id)
    }

    func record(_ pass: LessonPass, for section: LessonSection) {
        savePass(pass, for: section)
    }

    /// Kept and sent on as a pass is, and never among `passes(of:)`.
    func record(_ partial: PartialPass, for section: LessonSection) {
        savePass(partial, for: section)
    }

    private func savePass<Body: Encodable>(_ body: Body, for section: LessonSection) {
        save(LessonResult(kind: .pass, lessonId: lesson.id, targetId: section.id, at: Date(), device: device, body))
        exchange()
    }

    /// Time with a section playing or a timer running.
    func seconds(on targetId: String, at date: Date = Date()) -> Double {
        let ended = results.filter { $0.targetId == targetId && !isStillRunning($0) }.compactMap(\.stretch)
            .filter(\.targetKind.isStep).map(\.seconds)
        let live = running[targetId].flatMap { $0.kind.isStep ? max(date.timeIntervalSince($0.startedAt), 0) : nil } ?? 0
        return ended.reduce(live, +)
    }

    /// Time played and time open, including the run he is in and the lesson being open now.
    func playTime(at date: Date = Date()) -> LessonPlayTime {
        let ended = results.filter { !isStillRunning($0) && $0.id != runs.current?.id }.compactMap(LessonPlayTime.Stretch.init)
        let open = running[Self.openId].map {
            LessonPlayTime.Stretch(targetId: Self.openId, kind: .open, start: $0.startedAt, seconds: max(date.timeIntervalSince($0.startedAt), 0))
        }
        let run = runs.current.map { LessonPlayTime.Stretch(targetId: $0.targetId, kind: .played, start: $0.start, seconds: $0.seconds) }
        return LessonPlayTime(ended + [open, run].compactMap { $0 })
    }

    /// A key he struck at `time`, while on `targetId`.
    func played(at time: Date, on targetId: String) {
        if let ended = runs.key(at: time, on: targetId) { keep(ended) }
    }

    func openLesson() {
        start(Self.openId, kind: .open)
    }

    func closeLesson() {
        if let run = runs.end() { keep(run) }
        stop(Self.openId)
    }

    func isRunning(_ targetId: String) -> Bool {
        running[targetId] != nil
    }

    func start(_ targetId: String, kind: LessonStretch.Target) {
        guard running[targetId] == nil else { return }
        running[targetId] = Running(id: UUID().uuidString, kind: kind, startedAt: Date())
    }

    func stop(_ targetId: String) {
        guard let stretch = running.removeValue(forKey: targetId) else { return }
        save(result(for: stretch, targetId: targetId), isOpen: false)
        exchange()
    }

    /// One timer at a time: starting a step's timer ends the one that was running.
    func toggleTimer(_ timer: LessonTimer) {
        let wasRunning = isRunning(timer.id)
        for (targetId, stretch) in running where stretch.kind == .timer { stop(targetId) }
        if !wasRunning { start(timer.id, kind: .timer) }
    }

    func stopEverything() {
        closeLesson()
        running.keys.forEach(stop)
    }

    private func isStillRunning(_ result: LessonResult) -> Bool {
        running.values.contains { $0.id == result.id }
    }

    private func result(for stretch: Running, targetId: String) -> LessonResult {
        let body = LessonStretch(seconds: Date().timeIntervalSince(stretch.startedAt), targetKind: stretch.kind)
        return LessonResult(id: stretch.id, kind: .time, lessonId: lesson.id, targetId: targetId, at: stretch.startedAt, device: device, body)
    }

    private func keep(_ run: PlayedRuns.Run, isOpen: Bool = false) {
        guard run.seconds > 0 else { return }
        let body = LessonStretch(seconds: run.seconds, targetKind: .played)
        save(LessonResult(id: run.id, kind: .time, lessonId: lesson.id, targetId: run.targetId, at: run.start, device: device, body), isOpen: isOpen)
    }

    private func checkpoint() {
        saveRunning(isOpen: true)
        if let ended = runs.end(restingAt: Date()) {
            keep(ended)
        } else if let run = runs.current {
            keep(run, isOpen: true)
        }
    }

    private func saveRunning(isOpen: Bool) {
        for (targetId, stretch) in running {
            save(result(for: stretch, targetId: targetId), isOpen: isOpen)
        }
    }

    private func save(_ result: LessonResult, isOpen: Bool = false) {
        try? history.save(result, isOpen: isOpen)
        results = results.filter { $0.id != result.id } + [result]
    }

    private func reload() {
        results = (try? history.results(forLesson: lesson.id)) ?? []
        for section in lesson.sections {
            states[section.id] = try? history.state(lessonId: lesson.id, sectionId: section.id)
        }
    }

    private func exchange() {
        Task { [sync] in
            if await sync.sync() { reload() }
        }
    }
}
