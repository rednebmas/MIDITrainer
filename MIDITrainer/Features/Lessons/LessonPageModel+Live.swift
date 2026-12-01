import Combine
import Foundation

extension LessonPageModel {
    static func live(lesson: LessonBundle, store: LessonStore, keyboard: CoreMIDIAdapter, settingsStore: SettingsStore) -> LessonPageModel {
        let metronome = LessonMetronome(midiService: keyboard, settingsStore: settingsStore)
        let keys = keyboard.timedNotes.receive(on: DispatchQueue.main).share()
        let tempoKey = { (key: TimedNote) in settingsStore.lessons.tempoDirection(ofKey: Int(key.note)) }
        let notes = keys.filter { tempoKey($0) == nil }.eraseToAnyPublisher()
        let verifier = { (section: LessonSection) in
            LessonVerifiers.verifier(for: section) { store.script($0, ofLesson: lesson.id) }
        }
        let player = SectionPlayer(
            notes: notes, metronome: metronome, verifier: verifier, pageTurnLead: { Double(settingsStore.lessons.pageTurnLead) }
        )
        let model = LessonPageModel(
            lesson: lesson, pages: LessonPages(url: store.file(lesson.pdf, ofLesson: lesson.id)), book: liveBook(for: lesson),
            player: player, metronome: metronome, chat: LessonChat(), settingsStore: settingsStore,
            connectedInputs: keyboard.connectedInputsPublisher, notes: notes,
            tempoKeys: keys.compactMap(tempoKey).eraseToAnyPublisher()
        )
        #if DEBUG
        model.demo = LessonDemo.ifRequested(for: model, keyboard: keyboard)
        #endif
        return model
    }

    /// His real history, sent on to Memory Flash. A demo run keeps its own, which goes nowhere.
    private static func liveBook(for lesson: LessonBundle) -> LessonBook {
        #if DEBUG
        if let scratch = LessonDemo.scratchHistory() {
            return LessonBook(lesson: lesson, history: scratch, sync: LessonResultsSync(history: scratch) { false })
        }
        #endif
        let history = LessonHistoryRepository.live()
        return LessonBook(lesson: lesson, history: history, sync: LessonResultsSync(history: history))
    }
}
