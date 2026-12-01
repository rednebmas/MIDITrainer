import XCTest
@testable import MIDITrainer

enum LessonFixtures {
    static func script(_ name: String) -> String {
        let url = Bundle(for: LessonVerifierTests.self).url(forResource: name, withExtension: "js")!
        return try! String(contentsOf: url, encoding: .utf8)
    }

    static func bundle(_ date: String) -> LessonBundle {
        let url = Bundle(for: LessonVerifierTests.self).url(forResource: "lesson-\(date)", withExtension: "json")!
        return try! JSONDecoder().decode(LessonBundle.self, from: Data(contentsOf: url))
    }

    static func note(
        _ id: String, _ midi: Int, _ beat: Double, _ bar: Int, grace: Bool = false, tied: Bool = false, played: Bool = true,
        page: Int = 1
    ) -> LessonNote {
        LessonNote(
            id: id, midi: midi, bar: bar, beat: beat, beats: 1, grace: grace, tied: tied, staff: 0, played: played,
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
