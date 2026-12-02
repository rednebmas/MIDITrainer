import XCTest
@testable import MIDITrainer

/// The 12-02 walks offer two voicings of the right hand: the triads the page shows, and only their 3rd and 5th.
@MainActor
final class LessonVoicingTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-12-02")
    private let thirds = "3rd and 5th"
    private var history: LessonHistoryRepository!

    private var walk: LessonSection { lesson.section("score-1")! }
    private var longWalk: LessonSection { lesson.section("score-4")! }

    override func setUp() async throws {
        history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "voicing_\(UUID().uuidString).sqlite"))
    }

    private func book() -> LessonBook {
        LessonBook(lesson: lesson, history: history, sync: LessonResultsSync(history: history) { false }, device: "test")
    }

    private func cleanPass(voicing: String?) -> LessonPass {
        LessonPass(
            tempo: 60, clickOn: true, share: 1, clean: true, offMs: 10, leadMs: 0, missedBars: [], metronome: nil, voicing: voicing
        )
    }

    private func rightHand(_ section: LessonSection) -> [Int] {
        section.notes.filter { $0.staff == 0 && $0.beat == 0 }.map(\.midi).sorted()
    }

    func testTheBundleNamesTheVoicingsAndALessonWithoutThemOffersNone() {
        XCTAssertEqual(walk.voicingNames, ["Triads", thirds])
        XCTAssertEqual(walk.voicing, "Triads")
        XCTAssertEqual(lesson.voicingPDFs, ["voicing-2.pdf"])
        let older = LessonFixtures.bundle("2026-11-29").section("score-1")!
        XCTAssertEqual(older.voicingNames, [])
        XCTAssertNil(older.voicing)
        XCTAssertNil(book().voicing(of: older))
    }

    func testAnotherVoicingBringsItsOwnNotesMarksAndBeats() throws {
        let voiced = walk.voiced(thirds)
        XCTAssertEqual(rightHand(walk), [67, 71, 74], "G B D")
        XCTAssertEqual(rightHand(voiced), [71, 74], "B D")
        XCTAssertTrue(voiced.notes.allSatisfy { $0.id.hasPrefix("v2-") })
        let ids = Set(voiced.notes.map(\.id))
        XCTAssertTrue(try XCTUnwrap(voiced.marks).allSatisfy { Set($0.notes).isSubset(of: ids) })
        XCTAssertEqual(voiced.columns?.count, walk.columns?.count)
        XCTAssertEqual(voiced.bars, walk.bars, "every voicing takes the same room")
        XCTAssertEqual(voiced.voicing, thirds)
    }

    func testThePagesOwnVoicingOrAnUnknownNameIsTheSectionAsEngraved() {
        XCTAssertEqual(walk.voiced("Triads"), walk)
        XCTAssertEqual(walk.voiced(nil), walk)
        XCTAssertEqual(walk.voiced("Shells"), walk)
    }

    func testOnlyASectionInAnotherVoicingIsDrawnFromItsPDF() {
        XCTAssertEqual(lesson.overlays(onPage: 1), [])
        let shown = lesson.voiced { $0.id == "score-1" ? self.thirds : nil }
        let overlays = shown.overlays(onPage: 1)
        XCTAssertEqual(overlays.map(\.pdf), ["voicing-2.pdf"])
        let region = overlays[0].rect
        for note in shown.section("score-1")!.notes + walk.notes {
            XCTAssertTrue(region.contains(x: note.rect.x, y: note.rect.y) && region.contains(x: note.rect.maxX, y: note.rect.maxY))
        }
        XCTAssertEqual(shown.overlays(onPage: 2), [])
    }

    func testHePicksAVoicingForOneSectionAndItIsRemembered() throws {
        let book = book()
        XCTAssertEqual(book.voicing(of: walk), "Triads")
        book.set(voicing: thirds, for: walk)
        XCTAssertEqual(book.voicing(of: walk), thirds)
        XCTAssertEqual(book.voicing(of: longWalk), "Triads")
        XCTAssertEqual(rightHand(try XCTUnwrap(book.shown.section(walk.id))), [71, 74])
        XCTAssertEqual(self.book().voicing(of: walk), thirds, "remembered when the lesson is opened again")
        book.set(tempo: 70, for: walk)
        XCTAssertEqual(book.voicing(of: walk), thirds, "changing the tempo leaves the voicing alone")
    }

    func testAVoicingTheLessonNoLongerOffersFallsBackToThePagesOwn() throws {
        try history.setState(.init(tempo: 60, clickOn: true, voicing: "Shells"), lessonId: lesson.id, sectionId: walk.id)
        XCTAssertEqual(book().voicing(of: walk), "Triads")
    }

    func testTheDotsAreForTheVoicingHeIsOn() {
        let book = book()
        for _ in 0..<3 { book.record(cleanPass(voicing: thirds), for: walk) }
        XCTAssertEqual(book.progress(of: walk).filled, 0, "passes in the 3rd and 5th fill no triad dots")
        book.set(voicing: thirds, for: walk)
        XCTAssertTrue(book.progress(of: walk).isPassed)
        XCTAssertEqual(book.passes(of: walk).count, 3)
    }

    func testAPassKeptBeforeThereWereVoicingsWasPlayedInThePagesOwn() {
        let book = book()
        for _ in 0..<3 { book.record(cleanPass(voicing: nil), for: walk) }
        XCTAssertTrue(book.progress(of: walk).isPassed)
        XCTAssertEqual(book.passes(of: walk).map(\.voicing), ["Triads", "Triads", "Triads"])
        book.set(voicing: thirds, for: walk)
        XCTAssertEqual(book.progress(of: walk).filled, 0)
    }

    func testAPassSaysWhichVoicingItWasPlayedIn() throws {
        let verdict = LessonVerdict(green: [], share: 1, bars: [])
        let judged = JudgedPass(take: LessonFixtures.take([], [], clickOn: false), verdict: verdict)
        let run = SectionPlayer.Run(section: walk.voiced(thirds), tempo: 60, clickOn: false, selection: nil)
        let pass = SectionPlayer.Finished(run: run, pass: judged).kept(click: nil)
        XCTAssertEqual(pass.voicing, thirds)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pass)) as? [String: Any])
        XCTAssertEqual(body["voicing"] as? String, thirds)
        let older = #"{"tempo":60,"clickOn":true,"share":1,"clean":true,"offMs":null,"leadMs":null,"missedBars":[],"metronome":null}"#
        XCTAssertNil(try JSONDecoder().decode(LessonPass.self, from: Data(older.utf8)).voicing)
    }

    func testThePagePlaysTheSectionInTheVoicingHePicked() {
        let model = LessonFixtures.page(lesson, history: history, settings: SettingsStore(defaults: UserDefaults(suiteName: UUID().uuidString)!))
        model.pick(voicing: thirds, for: walk)
        XCTAssertEqual(model.lesson.section(walk.id)?.voicing, thirds)
        model.play(walk)
        XCTAssertEqual(model.runningSection?.voicing, thirds, "the copy of the section he pressed is played as he has it now")
        XCTAssertEqual(rightHand(model.runningSection!), [71, 74])
        model.stop()
    }
}
