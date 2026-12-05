import Combine
import XCTest
@testable import MIDITrainer

/// A click that makes no sound and keeps the loops it was given.
final class SilentClick: SectionClick {
    let lead = 0.5
    var loops: [LessonLoop] = []
    var retimed: [LessonLoop] = []
    var stops = 0
    func play(_ loop: LessonLoop) { loops.append(loop) }
    func retime(_ loop: LessonLoop) { retimed.append(loop) }
    func stop() { stops += 1 }
}

/// A keyboard that plays nothing and keeps what it was asked to play.
final class SilentKeyboard: SectionKeyboard {
    var played: [(notes: [LessonNote], loop: LessonLoop)] = []
    var retimed: [LessonLoop] = []
    var stops = 0
    func play(_ notes: [LessonNote], on loop: LessonLoop) { played.append((notes, loop)) }
    func retime(_ loop: LessonLoop) { retimed.append(loop) }
    func stop() { stops += 1 }
}

enum LessonFixtures {
    static func script(_ name: String) -> String {
        let url = Bundle(for: LessonVerifierTests.self).url(forResource: name, withExtension: "js")!
        return try! String(contentsOf: url, encoding: .utf8)
    }

    static func bundle(_ date: String) -> LessonBundle {
        let url = Bundle(for: LessonVerifierTests.self).url(forResource: "lesson-\(date)", withExtension: "json")!
        return try! JSONDecoder().decode(LessonBundle.self, from: Data(contentsOf: url))
    }

    /// A lesson opened afresh, as after he went back to the list or the app was closed. A test that plays to
    /// the click gives a `click` that makes no sound and a `clock` it moves itself, and one that has the
    /// keyboard play along gives a `keyboard` that makes no sound and a `midi` with an output.
    @MainActor
    static func page(
        _ lesson: LessonBundle, history: LessonHistoryRepository, settings: SettingsStore,
        keys: AnyPublisher<LessonKey, Never> = Empty().eraseToAnyPublisher(),
        notes: AnyPublisher<TimedNote, Never> = Empty().eraseToAnyPublisher(),
        click: SectionClick? = nil, keyboard: SectionKeyboard? = nil, midi: MockMIDIService = MockMIDIService(),
        clock: @escaping () -> TimeInterval = HostClock.now
    ) -> LessonPageModel {
        let metronome = LessonMetronome(midiService: midi, settingsStore: settings)
        let player = SectionPlayer(
            notes: notes, metronome: click ?? metronome, keyboard: keyboard, verifier: { _ in WrittenNotesVerifier() }, clock: clock
        )
        return LessonPageModel(
            pages: LessonPages(url: URL(fileURLWithPath: "/no-such.pdf")),
            book: LessonBook(lesson: lesson, history: history, sync: LessonResultsSync(history: history) { false }, device: "test"),
            player: player, metronome: metronome, chat: nil, settingsStore: settings, connectedInputs: Empty().eraseToAnyPublisher(),
            notes: notes, keys: keys
        )
    }

    static func note(
        _ id: String, _ midi: Int, _ beat: Double, _ bar: Int, grace: Bool = false, tied: Bool = false, played: Bool = true,
        page: Int = 1, staff: Int = 0
    ) -> LessonNote {
        LessonNote(
            id: id, midi: midi, bar: bar, beat: beat, beats: 1, grace: grace, tied: tied, staff: staff, played: played,
            page: page, rect: LessonRect(x: 0, y: 0, width: 0, height: 0)
        )
    }

    static func bar(_ number: Int, beat: Double, beats: Double, page: Int = 1) -> LessonBar {
        LessonBar(number: number, beat: beat, beats: beats, page: page, rect: LessonRect(x: 0, y: 0, width: 0, height: 0))
    }

    static func take(
        _ notes: [LessonNote], _ played: [(Int, Double?)], clickOn: Bool = true, params: JSONValue = .object([:])
    ) -> LessonTake {
        LessonTake(
            tempo: 60, clickOn: clickOn, window: 0.1, beatsPerBar: 4, params: params, notes: notes, bars: [],
            played: played.map { LessonTake.Hit(midi: $0.0, beat: $0.1) }
        )
    }
}

extension CleanStreak {
    /// A time through with both hands.
    mutating func take(clean: Bool, goal: Int) -> Int? {
        let pass = LessonPass(
            tempo: 60, clickOn: true, share: clean ? 1 : 0.5, clean: clean, offMs: nil, leadMs: nil, missedBars: [], metronome: nil
        )
        return take(EasierOffer.Try(hands: HandsPlayed(staves: [0, 1]), pass: pass), goal: goal)
    }
}
