import XCTest
@testable import MIDITrainer

/// The takes of `piano/scripts/test_verifiers.py` in the brain repo, with the results they must give. The Swift
/// verifier and the script it is defined by are both run on every written-notes take.
final class LessonVerifierTests: XCTestCase {
    private typealias Fixtures = LessonFixtures

    private let song = [
        LessonFixtures.note("a", 60, 0, 1), LessonFixtures.note("b", 64, 0, 1),
        LessonFixtures.note("c", 62, 4, 2), LessonFixtures.note("d", 65, 8, 3)
    ]
    private let thirds = [
        LessonFixtures.note("t1", 75, 0, 1), LessonFixtures.note("t2", 69, 4, 2), LessonFixtures.note("t3", 74, 8, 3)
    ]

    private func check(_ notes: [LessonNote], _ played: [(Int, Double?)], clickOn: Bool = true,
                       file: StaticString = #filePath, line: UInt = #line) -> LessonVerdict {
        let take = Fixtures.take(notes, played, clickOn: clickOn)
        let builtIn = WrittenNotesVerifier().verify(take)
        let script = ScriptVerifier(source: Fixtures.script("written-notes"))!.verify(take)
        XCTAssertEqual(builtIn, script, "the app and written-notes.js disagree", file: file, line: line)
        return builtIn
    }

    private func land(_ played: [(Int, Double?)], clickOn: Bool = true, params: JSONValue = .object([:])) -> LessonVerdict {
        ScriptVerifier(source: Fixtures.script("land-on-beat-one"))!.verify(Fixtures.take(thirds, played, clickOn: clickOn, params: params))
    }

    func testEveryNoteInTimeCounts() {
        let result = check(song, [(60, 0.02), (64, -0.03), (62, 4.05), (65, 8.0)])
        XCTAssertEqual(result.green.sorted(), ["a", "b", "c", "d"])
        XCTAssertEqual(result.share, 1)
        XCTAssertEqual(result.bars, [.init(number: 1, ok: true), .init(number: 2, ok: true), .init(number: 3, ok: true)])
    }

    func testALateOrWrongNoteIsLeftUnmarked() {
        let result = check(song, [(60, 0.0), (64, 0.3), (61, 4.0), (65, 8.0)])
        XCTAssertEqual(result.green.sorted(), ["a", "d"])
        XCTAssertEqual(result.share, 0.5)
        XCTAssertEqual(result.bars.map(\.ok), [false, false, true])
    }

    func testAddedNotesAreIgnored() {
        XCTAssertEqual(check(song, [(60, 0), (64, 0), (67, 0.5), (72, 1), (62, 4), (59, 4), (65, 8)]).share, 1)
    }

    func testAGraceNoteMayComeEarlyAndTheWindowFollowsTheTempo() {
        let notes = [Fixtures.note("g", 62, 4, 2, grace: true), Fixtures.note("c", 64, 4, 2)]
        XCTAssertEqual(check(notes, [(62, 3.7), (64, 4.0)]).share, 1)
        XCTAssertEqual(check(notes, [(62, 3.3), (64, 4.0)]).share, 0.5)
    }

    func testOneKeyPressCannotCountForTwoNotes() {
        let notes = [Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 60, 0.1, 1)]
        XCTAssertEqual(check(notes, [(60, 0.05)]).share, 0.5)
    }

    func testATiedNoteFollowsTheNoteItIsTiedFrom() {
        let notes = [Fixtures.note("a", 60, 0, 1), Fixtures.note("b", 60, 4, 2, tied: true)]
        let result = check(notes, [(60, 0)])
        XCTAssertEqual(result.green.sorted(), ["a", "b"])
        XCTAssertEqual(result.share, 1)
    }

    func testASingersLineIsNotExpected() {
        let notes = [Fixtures.note("a", 60, 0, 1), Fixtures.note("v", 72, 0, 1, played: false)]
        XCTAssertEqual(check(notes, [(60, 0)]).share, 1)
    }

    func testWithTheClickOffOnlyTheOrderMatters() {
        XCTAssertEqual(check(song, [(60, nil), (64, nil), (62, nil), (65, nil)], clickOn: false).share, 1)
        let skipped = check(song, [(60, nil), (64, nil), (65, nil)], clickOn: false)
        XCTAssertEqual(skipped.green.sorted(), ["a", "b", "d"])
    }

    func testLandingOnEachBarsNoteInAnyOctaveWithAnythingBetween() {
        let result = land([(63, 0.0), (65, 1), (67, 2.5), (81, 4.02), (60, 6), (62, 8.05)])
        XCTAssertEqual(result.green, ["t1", "t2", "t3"])
        XCTAssertEqual(result.share, 1)
    }

    func testABarMissedOrLandedLateDoesNotCount() {
        let result = land([(63, 0.0), (70, 4.0), (74, 8.4)])
        XCTAssertEqual(result.bars.map(\.ok), [true, false, false])
        XCTAssertEqual(result.share, 1.0 / 3, accuracy: 1e-9)
    }

    func testTheLeftHandCanBeLeftOut() {
        let lowOnly: [(Int, Double?)] = [(39, 0.0), (45, 4.0), (50, 8.0)]
        XCTAssertEqual(land(lowOnly).share, 1)
        XCTAssertEqual(land(lowOnly, params: .object(["above": .number(60)])).share, 0)
    }

    func testWithTheClickOffTheTargetsCountInOrder() {
        XCTAssertEqual(land([(63, nil), (60, nil), (69, nil), (74, nil)], clickOn: false).share, 1)
    }

    func testAScriptThatBreaksMarksNothing() {
        XCTAssertNil(ScriptVerifier(source: "this is not javascript"))
        let throwing = ScriptVerifier(source: "function verify(take) { throw new Error('no'); }")
        XCTAssertEqual(throwing?.verify(Fixtures.take(song, [(60, 0)])), .nothing)
    }

    func testAWholeRealSectionAgreesWithItsScript() {
        let section = Fixtures.bundle("2026-11-29").section("score-4")!
        let played = section.notes.filter(\.isTarget).enumerated().map { index, note in
            LessonTake.Hit(midi: note.midi + (index % 7 == 0 ? 1 : 0), beat: note.beat + Double(index % 5) * 0.04 - 0.08)
        }
        let take = LessonTake(
            tempo: 80, clickOn: true, window: 0.1, beatsPerBar: 3, params: section.verifier.params,
            notes: section.notes, bars: section.bars, played: played
        )
        let builtIn = WrittenNotesVerifier().verify(take)
        XCTAssertEqual(builtIn, ScriptVerifier(source: Fixtures.script("written-notes"))!.verify(take))
        XCTAssertGreaterThan(builtIn.share, 0.5)
        XCTAssertLessThan(builtIn.share, 1)
    }
}
