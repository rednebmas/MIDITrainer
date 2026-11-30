import XCTest
@testable import MIDITrainer

final class LessonCoverTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-12-01")

    private func column(_ beat: Double, x: Double, y: Double = 0.2) -> LessonColumn {
        LessonColumn(beat: beat, page: 1, rect: LessonRect(x: x, y: y, width: 0.1, height: 0.05))
    }

    func testASectionSaysHowManyBeatsToCoverAndWhereEachBeatIs() {
        let verse = lesson.section("score-1")!
        XCTAssertEqual(verse.hide, 1)
        XCTAssertEqual(verse.columns?.map(\.beat), (0..<64).map(Double.init))
        XCTAssertEqual(lesson.section("score-3")?.hide, 2)
    }

    func testALessonWrittenBeforeBeatsCouldBeCoveredCoversNothing() {
        let older = LessonFixtures.bundle("2026-11-29").section("score-1")!
        XCTAssertNil(older.hide)
        XCTAssertNil(older.columns)
        XCTAssertFalse(older.readsAhead)
        let run = SectionPlayer.Run(section: older, tempo: 60, clickOn: true, selection: nil, beatsCovered: 2)
        XCTAssertEqual(run.covered(atBeat: 0), [], "there is nowhere to put a card")
    }

    func testEveryNoteSitsUnderItsBeatsColumn() throws {
        for section in lesson.sections {
            let columns = try XCTUnwrap(section.columns)
            for note in section.notes {
                let rect = try XCTUnwrap(columns.last { $0.beat <= note.beat }).rect
                XCTAssertTrue(rect.x <= note.rect.x && note.rect.maxX <= rect.maxX, "\(section.id) \(note.id)")
                XCTAssertTrue(rect.y <= note.rect.y && note.rect.maxY <= rect.maxY, "\(section.id) \(note.id)")
            }
        }
    }

    func testTheBeatTheMusicIsOnIsCoveredAndAsManyAfterItAsTheSectionHides() {
        let columns = [column(0, x: 0.1), column(1, x: 0.2), column(2, x: 0.3), column(3, x: 0.4)]
        XCTAssertEqual(columns.covered(atBeat: 1.6, count: 1).map(\.beat), [1])
        XCTAssertEqual(columns.covered(atBeat: 1.6, count: 2).map(\.beat), [1, 2])
        XCTAssertEqual(columns.covered(atBeat: 3.2, count: 2).map(\.beat), [3, 0], "round to the top for the repeat")
        XCTAssertEqual(columns.covered(atBeat: 0, count: 9).map(\.beat), [0, 1, 2, 3], "no beat twice")
        XCTAssertEqual([LessonColumn]().covered(atBeat: 0, count: 1), [])
    }

    func testNothingIsCoveredUntilHeComesIn() {
        let chorus = lesson.section("score-3")!
        let run = SectionPlayer.Run(section: chorus, tempo: 60, clickOn: true, selection: nil, beatsCovered: 2)
        XCTAssertEqual(run.covered(atBeat: nil), [])
        XCTAssertEqual(run.covered(atBeat: 5.5).map(\.beat), [5, 6])
    }

    func testBarsOnRepeatCoverOnlyTheirOwnBeats() {
        let chorus = lesson.section("score-3")!
        let bars = BarSelection(sectionId: chorus.id, from: 2, to: 3)
        let run = SectionPlayer.Run(section: chorus, tempo: 60, clickOn: true, selection: bars, beatsCovered: 2)
        XCTAssertEqual(run.columns.map(\.beat), [4, 5, 6, 7, 8, 9, 10, 11])
        XCTAssertEqual(run.covered(atBeat: 11.2).map(\.beat), [11, 4])
    }

    func testTheRunCoversAsManyBeatsAsHeHasSetAndNoneWhenHeSetsNone() {
        let chorus = lesson.section("score-3")!
        let bar = SectionPlayer.Run(section: chorus, tempo: 60, clickOn: true, selection: nil, beatsCovered: 4)
        XCTAssertEqual(bar.covered(atBeat: 2.5).map(\.beat), [2, 3, 4, 5])
        let twoBars = SectionPlayer.Run(section: chorus, tempo: 60, clickOn: true, selection: nil, beatsCovered: 8)
        XCTAssertEqual(twoBars.covered(atBeat: 60).map(\.beat), [60, 61, 62, 63, 0, 1, 2, 3], "round to the top")
        let none = SectionPlayer.Run(section: chorus, tempo: 60, clickOn: true, selection: nil, beatsCovered: 0)
        XCTAssertEqual(none.covered(atBeat: 2.5), [])
        let unset = SectionPlayer.Run(section: chorus, tempo: 60, clickOn: true, selection: nil)
        XCTAssertEqual(unset.covered(atBeat: 2.5), [], "the bundle's number is only where his starts")
    }

    func testBeatsCanBeCoveredFromNoneUpToTwoFullBars() {
        let chorus = lesson.section("score-3")!
        XCTAssertTrue(chorus.readsAhead)
        XCTAssertEqual(chorus.mostCovered, 8)
        XCTAssertEqual([-1, 0, 5, 8, 9].map(chorus.coverable), [0, 0, 5, 8, 8])
        let waltz = LessonFixtures.bundle("2026-11-29").section("score-4")!
        XCTAssertEqual(waltz.mostCovered, 6, "two bars of three")
    }

    func testTheNumberCoveredReadsAsWords() {
        XCTAssertEqual(CoveredBeats.label(1), "1 beat covered")
        XCTAssertEqual(CoveredBeats.label(4), "4 beats covered")
        XCTAssertNil(CoveredBeats.label(0))
        XCTAssertNil(CoveredBeats.label(nil))
    }

    func testCoveredBeatsThatTouchMakeOneCardAndOthersTheirOwn() {
        let touching = LessonRect.runs(of: [column(1, x: 0.2), column(0, x: 0.1)].map(\.rect))
        XCTAssertEqual(touching.map(\.x), [0.1])
        XCTAssertEqual(touching[0].maxX, 0.3, accuracy: 0.0001)
        let acrossALineBreak = [column(3, x: 0.8), column(4, x: 0.1, y: 0.4)].map(\.rect)
        XCTAssertEqual(LessonRect.runs(of: acrossALineBreak).count, 2)
        let endsOfOneLine = [column(3, x: 0.8), column(0, x: 0.1)].map(\.rect)
        XCTAssertEqual(LessonRect.runs(of: endsOfOneLine).count, 2, "the beats between them stay in view")
    }

    func testTwoBeatsOnOneLineOfTheRealPageAreOneCard() throws {
        let columns = try XCTUnwrap(lesson.section("score-3")?.columns)
        XCTAssertEqual(LessonRect.runs(of: columns.covered(atBeat: 3, count: 2).map(\.rect)).count, 1, "across a bar line")
        XCTAssertEqual(LessonRect.runs(of: columns.covered(atBeat: 15, count: 2).map(\.rect)).count, 2, "across a line break")
    }
}
