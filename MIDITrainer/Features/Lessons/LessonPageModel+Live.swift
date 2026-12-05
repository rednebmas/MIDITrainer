import Combine
import Foundation

extension LessonPageModel {
    private static var opened = 0

    static func live(lesson: LessonBundle, store: LessonStore, keyboard: CoreMIDIAdapter, settingsStore: SettingsStore) -> LessonPageModel {
        opened += 1
        let name = "lesson page \(opened) (\(lesson.id))"
        let metronome = LessonMetronome(midiService: keyboard, settingsStore: settingsStore, owner: name)
        let keys = keyboard.timedNotes.receive(on: DispatchQueue.main).share()
        let action = { (key: TimedNote) in settingsStore.lessons.action(ofKey: Int(key.note)) }
        let notes = keys.filter { action($0) == nil }.eraseToAnyPublisher()
        let verifier = { (section: LessonSection) in
            LessonVerifiers.verifier(for: section) { store.script($0, ofLesson: lesson.id) }
        }
        let player = SectionPlayer(
            notes: notes, metronome: metronome,
            keyboard: LessonKeyboard(midiService: keyboard, settingsStore: settingsStore, owner: name),
            verifier: verifier, pageTurnLead: { Double(settingsStore.lessons.pageTurnLead) }
        )
        let model = LessonPageModel(
            pages: LessonPages(lesson: lesson) { store.file($0, ofLesson: lesson.id) }, book: liveBook(for: lesson),
            player: player, metronome: metronome, chat: LessonChat(), settingsStore: settingsStore, pencil: livePencil(for: lesson),
            connectedInputs: keyboard.connectedInputsPublisher, notes: notes,
            keys: keys.compactMap(action).eraseToAnyPublisher(), name: name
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

    /// What he writes on the lesson, sent on to his other device. A demo run keeps none of it.
    private static func livePencil(for lesson: LessonBundle) -> LessonPencil {
        #if DEBUG
        if LessonDemo.isRequested { return LessonPencil(lessonId: lesson.id) }
        #endif
        let ink = LessonInkRepository.live()
        return LessonPencil(lessonId: lesson.id, repository: ink, sync: LessonInkSync(ink: ink))
    }
}
