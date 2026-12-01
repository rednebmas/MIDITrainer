import XCTest
@testable import MIDITrainer

final class LessonChimeTests: XCTestCase {
    private let carols = LessonFixtures.bundle("2026-12-01")

    /// Em7 then F#m7 in the left hand, the bass note on 1 and the voicing on 2, as "My Favorite Things" opens.
    private func opening(octavesUp: Int = 0) -> [LessonNote] {
        let written = [(40, 0.0, 1), (50, 1.0, 1), (55, 1.0, 1), (59, 1.0, 1), (42, 3.0, 2), (52, 4.0, 2), (57, 4.0, 2), (61, 4.0, 2)]
        return written.enumerated().map { LessonFixtures.note("n\($0.offset)", $0.element.0 + 12 * octavesUp, $0.element.1, $0.element.2) }
    }

    func testTheChordIsTheOneTheWrittenNotesDwellOn() {
        XCTAssertEqual(
            LessonChord(dwelledOnIn: opening()), LessonChord(root: 4, quality: .minor),
            "E minor, which the bars open on, though A major's notes last as long"
        )
        XCTAssertEqual(LessonChord(dwelledOnIn: carols.section("score-1")!.notes), LessonChord(root: 7, quality: .major))
        XCTAssertEqual(
            LessonChord(dwelledOnIn: carols.section("score-3")!.notes), LessonChord(root: 7, quality: .major),
            "a tune that dwells on B and never has an F sharp is on G major, not B minor"
        )
    }

    func testBarsThatSpellOutNoChordTakeTheSectionsChord() {
        let chorus = carols.section("score-3")!
        let firstBar = chorus.notes.filter { $0.bar == 1 }
        XCTAssertNil(LessonChord(dwelledOnIn: firstBar), "one note is no chord")
        XCTAssertEqual(LessonChime(playing: firstBar, of: chorus), LessonChime(root: 67, quality: .major))
    }

    func testTheChimeIsInTheOctaveOfTheMusicAsFarAsItsClipsReach() {
        let section = carols.section("score-1")!
        XCTAssertEqual(LessonChime(playing: opening(), of: section).resourceName, "lesson-chime-minor-64", "bass clef: the lowest run")
        XCTAssertEqual(LessonChime(playing: opening(octavesUp: 1), of: section).root, 64)
        XCTAssertEqual(LessonChime(playing: opening(octavesUp: 2), of: section).root, 76)
        XCTAssertEqual(LessonChime(playing: opening(octavesUp: 4), of: section).root, 76, "very high: the highest run")
    }
}

@MainActor
final class LessonChimeClipTests: XCTestCase {
    func testEveryChimeHasABundledClipThePlayerCanPlay() {
        let clips = ClipPlayer()
        for root in LessonChime.roots {
            for quality in LessonChord.Quality.allCases {
                let chime = LessonChime(root: root, quality: quality)
                XCTAssertGreaterThan(clips.play(chime.resourceName), 1, chime.resourceName)
            }
        }
    }
}
