import Combine
import UIKit

/// What he has done in one lesson: its passes, the tempo he left each section on, where he left the lesson, and
/// the time he has spent, including what is running now. Everything is kept on the device, and the passes and
/// the time are sent on to Memory Flash.
final class LessonBook: ObservableObject {
    struct Running: Equatable {
        let id: String
        let kind: LessonStretch.Target
        let startedAt: Date
    }

    private static let checkpointSeconds = 15.0

    let lesson: LessonBundle
    @Published private(set) var results: [LessonResult] = []
    @Published private(set) var states: [String: LessonHistoryRepository.SectionState] = [:]
    @Published private(set) var running: [String: Running] = [:]

    private let history: LessonHistoryRepository
    private let sync: LessonResultsSync
    private let device: String
    private var checkpoints: AnyCancellable?

    init(lesson: LessonBundle, history: LessonHistoryRepository, sync: LessonResultsSync, device: String = UIDevice.current.name) {
        self.lesson = lesson
        self.history = history
        self.sync = sync
        self.device = device
        try? history.closeOpenStretches()
        reload()
        exchange()
        checkpoints = Timer.publish(every: Self.checkpointSeconds, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.saveRunning(isOpen: true) }
    }

    func passes(of section: LessonSection) -> [LessonPass] {
        results.filter { $0.targetId == section.id }.compactMap(\.pass)
    }

    func tempo(of section: LessonSection) -> Int {
        let tempo = states[section.id]?.tempo ?? passes(of: section).last?.tempo ?? section.tempo
        return min(max(tempo, LessonSection.tempos.lowerBound), LessonSection.tempos.upperBound)
    }

    func clickOn(of section: LessonSection) -> Bool {
        states[section.id]?.clickOn ?? true
    }

    /// How many beats are covered while he plays a section that has him read ahead: where he left the number,
    /// or where the lesson starts it. Nil for any other section.
    func covered(of section: LessonSection) -> Int? {
        guard section.readsAhead, let start = section.hide else { return nil }
        return section.coverable(states[section.id]?.covered ?? start)
    }

    func progress(of section: LessonSection) -> SectionProgress {
        SectionProgress(
            passes: passes(of: section), tempo: tempo(of: section), covered: covered(of: section), requirement: section.requirement
        )
    }

    func set(tempo: Int? = nil, clickOn: Bool? = nil, covered: Int? = nil, for section: LessonSection) {
        let state = LessonHistoryRepository.SectionState(
            tempo: tempo ?? self.tempo(of: section), clickOn: clickOn ?? self.clickOn(of: section),
            covered: covered ?? states[section.id]?.covered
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
        save(LessonResult(kind: .pass, lessonId: lesson.id, targetId: section.id, at: Date(), device: device, pass))
        exchange()
    }

    func seconds(on targetId: String, at date: Date = Date()) -> Double {
        stretches(at: date) { $0 == targetId }.map(\.seconds).reduce(0, +)
    }

    /// Time spent in the whole lesson, counting a moment once even when a timer and a section ran together.
    func total(at date: Date = Date()) -> Double {
        LessonTime.total(stretches(at: date) { _ in true })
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
        running.keys.forEach(stop)
    }

    private func stretches(at date: Date, where matches: (String) -> Bool) -> [(start: Date, seconds: Double)] {
        let ended = results.filter { matches($0.targetId) && !isStillRunning($0) }
            .compactMap { result in result.stretch.map { (start: result.at, seconds: $0.seconds) } }
        let live = running.filter { matches($0.key) }.values
            .map { (start: $0.startedAt, seconds: max(date.timeIntervalSince($0.startedAt), 0)) }
        return ended + live
    }

    private func isStillRunning(_ result: LessonResult) -> Bool {
        running.values.contains { $0.id == result.id }
    }

    private func result(for stretch: Running, targetId: String) -> LessonResult {
        let body = LessonStretch(seconds: Date().timeIntervalSince(stretch.startedAt), targetKind: stretch.kind)
        return LessonResult(id: stretch.id, kind: .time, lessonId: lesson.id, targetId: targetId, at: stretch.startedAt, device: device, body)
    }

    private func saveRunning(isOpen: Bool) {
        for (targetId, stretch) in running {
            save(result(for: stretch, targetId: targetId), isOpen: isOpen)
        }
    }

    private func save(_ result: LessonResult, isOpen: Bool = false) {
        try? history.save(result, isOpen: isOpen)
        results.removeAll { $0.id == result.id }
        results.append(result)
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
