import XCTest
@testable import MIDITrainer

final class LessonGreenTests: XCTestCase {
    private static let head = "[0.5, 0.5, 0.02, 0.01]"
    private static let sharp = LessonRect(x: 0.47, y: 0.49, width: 0.01, height: 0.03)
    private static let stem = LessonRect(x: 0.5, y: 0.5, width: 0.001, height: 0.04)
    private static let nextStem = LessonRect(x: 0.2, y: 0.1, width: 0.001, height: 0.04)

    /// A chord of B and D sharp on page 1, with its sharp sign and its stem, and one note on page 2.
    private let lesson: LessonBundle = {
        func note(_ id: String, _ midi: Int, page: Int) -> String {
            """
            {"id": "\(id)", "midi": \(midi), "bar": 1, "beat": 0, "beats": 1, "grace": false, "tied": false,
             "staff": 0, "played": true, "page": \(page), "rect": \(head)}
            """
        }
        let json = """
        {"version": 1, "id": "2026-01-05", "date": "2026-01-05", "title": "Test", "minutes": 10, "pdf": "lesson.pdf",
         "pages": [{"width": 612, "height": 792}, {"width": 612, "height": 792}], "timers": [],
         "sections": [{"id": "score-1", "name": "Chord", "step": null, "tempo": 60,
           "requirement": {"cleanPasses": 3, "share": 0.9}, "verifier": {"id": "written-notes", "script": null, "params": {}},
           "beatsPerBar": 3, "anchor": {"page": 1, "x": 0.1, "y": 0.5}, "bars": [],
           "notes": [\(note("b", 47, page: 1)), \(note("d-sharp", 51, page: 1)), \(note("next", 48, page: 2))],
           "marks": [{"notes": ["d-sharp"], "page": 1, "rect": [0.47, 0.49, 0.01, 0.03]},
                     {"notes": ["b", "d-sharp"], "page": 1, "rect": [0.5, 0.5, 0.001, 0.04]},
                     {"notes": ["next"], "page": 2, "rect": [0.2, 0.1, 0.001, 0.04]}]}]}
        """
        return try! JSONDecoder().decode(LessonBundle.self, from: Data(json.utf8))
    }()

    func testAnAccidentalTurnsGreenWithItsNote() {
        let green = lesson.green(of: ["d-sharp"], onPage: 1)
        XCTAssertEqual(green.heads.count, 1)
        XCTAssertEqual(green.marks, [Self.sharp])
        XCTAssertEqual(green.unturned, [Self.stem], "the stem of a chord he played half of keeps its color")
    }

    func testAStemTurnsGreenOnceEveryNoteOfItsChordHas() {
        let half = lesson.green(of: ["b"], onPage: 1)
        XCTAssertEqual(half.marks, [])
        XCTAssertEqual(half.unturned, [Self.sharp, Self.stem])
        let whole = lesson.green(of: ["b", "d-sharp"], onPage: 1)
        XCTAssertEqual(whole.marks, [Self.sharp, Self.stem])
        XCTAssertEqual(whole.unturned, [])
    }

    func testOnlyThePageBeingShownIsPainted() {
        let all: Set = ["b", "d-sharp", "next"]
        XCTAssertEqual(lesson.green(of: all, onPage: 1).heads.count, 2)
        let second = lesson.green(of: all, onPage: 2)
        XCTAssertEqual(second.heads.count, 1)
        XCTAssertEqual(second.marks, [Self.nextStem])
        XCTAssertEqual(lesson.green(of: [], onPage: 2).unturned, [Self.nextStem])
    }

    func testAMarkThatNamesNoNotesNeverTurns() {
        let mark = LessonMark(notes: [], page: 1, rect: Self.stem)
        XCTAssertFalse(mark.turns(with: []))
        XCTAssertFalse(mark.turns(with: ["b"]))
    }

    func testALessonWrittenBeforeMarksColorsNoteHeadsOnly() throws {
        let older = LessonFixtures.bundle("2026-11-29")
        let section = try XCTUnwrap(older.section("score-1"))
        XCTAssertNil(section.marks)
        let green = older.green(of: Set(section.notes.map(\.id)), onPage: section.anchor.page)
        XCTAssertFalse(green.heads.isEmpty)
        XCTAssertEqual(green.marks, [])
        XCTAssertEqual(green.unturned, [])
    }
}
