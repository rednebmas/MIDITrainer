import Combine
import XCTest
@testable import MIDITrainer

/// His timing on each note, read from the keys he struck and drawn under the music.
final class LessonTickTests: XCTestCase {
    private typealias Fixtures = LessonFixtures

    /// Two notes a beat apart and a chord on the third beat, at 60, so a beat is a second. The window is 0.1 s.
    private let notes = [
        LessonFixtures.note("a", 60, 0, 1), LessonFixtures.note("b", 62, 1, 1),
        LessonFixtures.note("c", 64, 2, 1), LessonFixtures.note("e", 67, 2, 1)
    ]

    private func timings(_ played: [(Int, Double?)], notes: [LessonNote]? = nil) -> [String: Double] {
        var probe = TimingProbe()
        return probe.timings(in: Fixtures.take(notes ?? self.notes, played), by: WrittenNotesVerifier())
    }

    private func assertTimings(_ found: [String: Double], _ wanted: [String: Double], line: UInt = #line) {
        XCTAssertEqual(Set(found.keys), Set(wanted.keys), line: line)
        for (note, seconds) in wanted {
            XCTAssertEqual(found[note] ?? .nan, seconds, accuracy: 0.0001, note, line: line)
        }
    }

    func testABandIsTheShareOfTheWindowANoteWasOffBy() {
        let band = { TimingBand(seconds: $0, window: 0.1) }
        XCTAssertEqual([0, 0.035, -0.035].map(band), [.tight, .tight, .tight])
        XCTAssertEqual([0.036, -0.07].map(band), [.near, .near])
        XCTAssertEqual([0.071, -0.1, 0.1].map(band), [.edge, .edge, .edge])
        XCTAssertEqual([0.101, -0.2].map(band), [.outside, .outside])
        XCTAssertEqual(TimingBand(seconds: 0.03, window: 0.07), .near, "a tighter window makes the same note looser")
    }

    func testEachNoteHasTheTimeOfTheKeyThatCountedForItEarlyOrLate() {
        assertTimings(timings([(60, 0.03), (62, 0.92), (64, 2), (67, 2.05)]), ["a": 0.03, "b": -0.08, "c": 0, "e": 0.05])
    }

    func testAKeyOutsideTheWindowIsStillItsNotesUpToTwiceTheWindow() {
        assertTimings(timings([(60, 0.15), (62, 0.81)]), ["a": 0.15, "b": -0.19])
        assertTimings(timings([(60, 0.25), (62, 0.5)]), [:])
    }

    func testAWrongKeyANoteNotStruckAndAKeyWithNoBeatHaveNoTiming() {
        assertTimings(timings([(61, 0), (62, 1.02), (64, nil)]), ["b": 0.02])
    }

    func testTheKeyThatCountedIsTheNotesOverOneThatDidNotAndThenTheNearer() {
        assertTimings(timings([(60, -0.12), (60, 0.09), (62, 1.06), (62, 0.97)]), ["a": 0.09, "b": -0.03])
    }

    func testAGraceNoteATiedNoteAndANoteThatIsNotHisHaveNoTiming() {
        let notes = [
            Fixtures.note("g", 59, 1, 1, grace: true), Fixtures.note("a", 60, 1, 1), Fixtures.note("t", 60, 2, 1, tied: true),
            Fixtures.note("v", 72, 1, 1, played: false)
        ]
        assertTimings(timings([(59, 0.9), (60, 1.04), (72, 1)], notes: notes), ["a": 0.04])
    }

    func testSecondsFollowTheTempo() {
        var take = Fixtures.take(notes, [(60, 0.1)])
        take.tempo = 120
        var probe = TimingProbe()
        assertTimings(probe.timings(in: take, by: WrittenNotesVerifier()), ["a": 0.05])
    }

    /// The 12-06 lesson's "Drop in": the left hand's root on the One and one mark for the right hand, which any
    /// note of the chord fills. The verifier is a script, and nothing here knows how it matches keys to notes.
    func testTheTimingOfAMarkHeFillsWithANoteOfHisOwnIsReadFromAVerifierThatCameWithTheLesson() throws {
        let verifier = try XCTUnwrap(ScriptVerifier(source: Fixtures.script("slots")))
        let notes = [Fixtures.note("root", 40, 0, 1, staff: 1), Fixtures.note("mark", 71, 1, 1)]
        var take = Fixtures.take(notes, [(52, 0.02), (68, 1.06), (64, 3)], params: .object(["split": .number(60)]))
        take.window = 0.07
        take.bars = [Fixtures.bar(1, beat: 0, beats: 4)]
        var probe = TimingProbe()
        assertTimings(probe.timings(in: take, by: verifier), ["root": 0.02, "mark": 0.06])
        take.played = [LessonTake.Hit(midi: 40, beat: 0), LessonTake.Hit(midi: 68, beat: 0.9)]
        assertTimings(probe.timings(in: take, by: verifier), ["root": 0, "mark": -0.1])
    }

    func testAVerdictSaysHowATimeThroughWentInAFewWords() {
        let verdict = { TimingVerdict(seconds: $0, window: 0.1) }
        XCTAssertEqual(verdict([0.01, -0.02, 0.012, -0.004])?.text, "on the click · ±11 ms")
        XCTAssertEqual(verdict([0.01, -0.02, 0.012, -0.004])?.isOnTheClick, true)
        XCTAssertEqual(verdict([0.06, 0.07, 0.05, 0.068])?.text, "late · 64 ms")
        XCTAssertEqual(verdict([-0.04, -0.06, -0.02, -0.05])?.text, "early · 45 ms")
        XCTAssertEqual(verdict([0.06, -0.05, 0.04, -0.045])?.text, "loose · ±48 ms")
        XCTAssertEqual(verdict([0.06, -0.05, 0.04, -0.045])?.isOnTheClick, false)
        XCTAssertNil(verdict([0.01, 0.02]), "two notes say nothing about a time through")
    }

    // MARK: - The judge

    /// Tempo 60: the first One is at 104 and a time through lasts 4 seconds.
    private func judge(showsTiming: Bool = true) -> TimedJudge {
        var take = Fixtures.take(notes, [])
        take.bars = [Fixtures.bar(1, beat: 0, beats: 4)]
        let loop = LessonLoop(tempo: 60, beatsPerBar: 4, length: 4, startingAt: 100)
        return TimedJudge(loop: loop, take: take, verifier: WrittenNotesVerifier(), showsTiming: showsTiming)
    }

    func testTheJudgeReadsHisTimingAsHePlaysWhenItIsShownAndNotOtherwise() {
        var shown = judge(), hidden = judge(showsTiming: false)
        for (midi, time) in [(60, 104.04), (62, 104.93)] {
            _ = shown.strike(midi, at: time)
            _ = hidden.strike(midi, at: time)
        }
        assertTimings(shown.timings, ["a": 0.04, "b": -0.07])
        XCTAssertEqual(shown.green, ["a", "b"])
        XCTAssertEqual(hidden.timings, [:])
        XCTAssertEqual(hidden.green, ["a", "b"], "what counts is the same with his timing shown or not")
    }

    func testANewTimeThroughStartsWithNoTimingOfItsOwn() {
        var judge = judge()
        _ = judge.strike(60, at: 104.04)
        _ = judge.advance(to: 108.5)
        XCTAssertEqual(judge.timings, [:])
        _ = judge.strike(62, at: 109.02)
        assertTimings(judge.timings, ["b": 0.02])
    }

    func testATimingOutsideTheWindowIsReadForANoteThatDidNotCount() {
        var judge = judge()
        _ = judge.strike(60, at: 104.16)
        XCTAssertEqual(judge.green, [])
        assertTimings(judge.timings, ["a": 0.16])
    }

    // MARK: - On the page

    private let lesson = LessonFixtures.bundle("2026-12-12")
    private var section: LessonSection { lesson.section("score-1")! }

    func testASectionOffersHisTimingWhereItsBundleFoundRoomForTheTicks() {
        XCTAssertTrue(section.offersTiming)
        XCTAssertNil(section.timing)
        XCTAssertFalse(Fixtures.bundle("2026-11-29").section("score-1")!.offersTiming, "a bundle from before has no rows")
    }

    func testEveryNoteHasATickUnderItOnTheRowOfItsLine() throws {
        let ticks = section.ticks(for: section.notes, timing: SectionTiming())
        let rows = try XCTUnwrap(section.ticks)
        XCTAssertEqual(ticks.count, 8)
        XCTAssertEqual(ticks.map(\.y), Array(repeating: rows[0].y, count: 4) + Array(repeating: rows[1].y, count: 4))
        for (tick, note) in zip(ticks, section.notes) {
            XCTAssertEqual(tick.x, note.rect.x + note.rect.width / 2, accuracy: 0.0001)
            XCTAssertGreaterThan(tick.y, note.rect.maxY)
            XCTAssertNil(tick.seconds)
        }
        XCTAssertEqual(section.tickLabels(for: section.notes), [], "one hand's rows need no letter")
    }

    func testATickShowsThisTimeThroughAndTheOneBeforeWhereHeHasNotPlayedOverIt() {
        let first = section.notes[0].id, second = section.notes[1].id
        let timing = SectionTiming(now: [first: 0.03], before: [first: -0.09, second: 0.12])
        let ticks = section.ticks(for: section.notes, timing: timing)
        XCTAssertEqual(ticks.prefix(3).map(\.seconds), [0.03, 0.12, nil])
        XCTAssertEqual(ticks.prefix(3).map(\.isFromBefore), [false, true, false])
        XCTAssertEqual(ticks.prefix(2).map(\.band), [.tight, .outside])
    }

    func testOnlyTheNotesOfWhatIsBeingPlayedHaveTicks() {
        let bars = BarSelection(sectionId: section.id, from: 5, to: 6)
        XCTAssertEqual(section.ticks(for: bars.notes(of: section), timing: SectionTiming()).count, 2)
    }

    func testTheNotesOfAChordShareATickAtTheMeanOfTheirTimes() throws {
        let chord = try chordSection()
        let ticks = chord.ticks(for: chord.notes, timing: SectionTiming(now: ["n1": 0.02, "n2": 0.06]))
        XCTAssertEqual(ticks.count, 2)
        XCTAssertEqual(ticks[0].seconds ?? .nan, 0.04, accuracy: 0.0001)
        XCTAssertEqual(ticks[0].band, .near)
        let oneOutside = chord.ticks(for: chord.notes, timing: SectionTiming(now: ["n1": 0.05, "n2": 0.11]))
        XCTAssertEqual(oneOutside[0].band, .outside, "a chord with a note that did not count is not shown as one that did")
        XCTAssertEqual(ticks[0].y, 0.3)
        XCTAssertEqual(ticks[1].y, 0.32)
        XCTAssertEqual(chord.tickLabels(for: chord.notes).map(\.text), ["R", "L"])
    }

    func testTheSpotlightOfBarsOnRepeatTakesInTheirTicksWhenHisTimingIsShown() throws {
        let bars = BarSelection(sectionId: section.id, from: 1, to: 2)
        let plain = try XCTUnwrap(bars.spotlight(of: section, onPage: 1).first)
        let lit = try XCTUnwrap(bars.spotlight(of: section, onPage: 1, withTicks: true).first)
        XCTAssertEqual(lit.y, plain.y)
        XCTAssertGreaterThan(lit.maxY, try XCTUnwrap(section.ticks)[0].y)
        XCTAssertLessThan(plain.maxY, lit.maxY)
    }

    /// One bar for two hands: a chord of two notes over a bass note, with a row of ticks for each staff.
    private func chordSection() throws -> LessonSection {
        let json = """
        {"id": "score-1", "name": "Chord", "step": 1, "tempo": 60, "requirement": {"cleanPasses": 3, "share": 0.9},
         "verifier": {"id": "written-notes", "script": null, "params": {}}, "beatsPerBar": 4,
         "anchor": {"page": 1, "x": 0.1, "y": 0.2},
         "bars": [{"number": 1, "beat": 0, "beats": 4, "page": 1, "rect": [0.1, 0.15, 0.8, 0.1]}],
         "notes": [
          {"id": "n1", "midi": 64, "bar": 1, "beat": 0, "beats": 4, "grace": false, "tied": false, "staff": 0, "played": true, "page": 1, "rect": [0.2, 0.17, 0.01, 0.007]},
          {"id": "n2", "midi": 67, "bar": 1, "beat": 0, "beats": 4, "grace": false, "tied": false, "staff": 0, "played": true, "page": 1, "rect": [0.2, 0.16, 0.01, 0.007]},
          {"id": "n3", "midi": 40, "bar": 1, "beat": 0, "beats": 4, "grace": false, "tied": false, "staff": 1, "played": true, "page": 1, "rect": [0.2, 0.24, 0.01, 0.007]}],
         "ticks": [{"staff": 0, "page": 1, "bars": [1, 1], "y": 0.3}, {"staff": 1, "page": 1, "bars": [1, 1], "y": 0.32}], "timing": true}
        """
        return try JSONDecoder().decode(LessonSection.self, from: Data(json.utf8))
    }
}

/// The switch in a section's tempo panel, and what the page shows while he plays with it on.
@MainActor
final class LessonTimingSwitchTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-12-12")
    private let keys = PassthroughSubject<TimedNote, Never>()
    private let click = SilentClick()
    private var history: LessonHistoryRepository!
    private var settings: SettingsStore!
    private var now = 100.0
    private var model: LessonPageModel!

    private var section: LessonSection { lesson.section("score-1")! }

    override func setUp() async throws {
        history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "ticks_\(UUID().uuidString).sqlite"))
        settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonTimingSwitchTests-\(UUID().uuidString)")!)
        model = page()
        model.arrive()
        model.book.set(tempo: 60, clickOn: true, for: section)
    }

    override func tearDown() async throws {
        model.leave()
    }

    private func page(_ lesson: LessonBundle? = nil) -> LessonPageModel {
        LessonFixtures.page(
            lesson ?? self.lesson, history: history, settings: settings, notes: keys.eraseToAnyPublisher(), click: click, clock: { self.now }
        )
    }

    private func strike(_ note: LessonNote, off seconds: Double, on loop: LessonLoop) async {
        now = loop.time(ofLoopBeat: note.beat) + seconds
        keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: now + 0.004))
        await waitFor { self.model.player.timed?.timing.now[note.id] != nil }
    }

    func testItIsOffUntilHeSwitchesItOnAndIsRememberedForThatSectionAlone() {
        XCTAssertFalse(model.book.timing(of: section))
        model.toggleTiming(of: section)
        XCTAssertTrue(model.book.timing(of: section))
        XCTAssertFalse(model.book.timing(of: lesson.section("step-2")!))
        model.book.set(tempo: 64, for: section)
        model.leave()
        model = page()
        XCTAssertTrue(model.book.timing(of: section), "kept on the device with the section's tempo and click")
        model.toggleTiming(of: section)
        XCTAssertFalse(page().book.timing(of: section))
    }

    func testALessonCanStartItOnAndHeCanStillSwitchItOff() throws {
        var data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(lesson)) as! [String: Any]
        var sections = data["sections"] as! [[String: Any]]
        sections[0]["timing"] = true
        data["sections"] = sections
        let onFromTheStart = try JSONDecoder().decode(LessonBundle.self, from: JSONSerialization.data(withJSONObject: data))
        model.leave()
        model = page(onFromTheStart)
        let section = try XCTUnwrap(onFromTheStart.section("score-1"))
        XCTAssertTrue(model.book.timing(of: section))
        model.toggleTiming(of: section)
        XCTAssertFalse(model.book.timing(of: section))
        XCTAssertFalse(page(onFromTheStart).book.timing(of: section), "his own choice outlasts the lesson's")
    }

    func testASectionWithNoRoomForTheTicksNeverShowsHisTiming() {
        let old = LessonFixtures.bundle("2026-11-29")
        let model = page(old)
        let section = old.section("score-1")!
        model.toggleTiming(of: section)
        XCTAssertFalse(model.book.timing(of: section))
    }

    func testWithTheClickOffThereIsNoBeatToHoldHisTimingTo() {
        model.toggleTiming(of: section)
        XCTAssertNil(model.timingCaption(of: section))
        model.toggleClick(of: section)
        XCTAssertEqual(model.timingCaption(of: section), "Only with the click on")
        XCTAssertFalse(model.showsTiming(section))
        model.play(section)
        XCTAssertEqual(model.player.run?.showsTiming, false)
        XCTAssertEqual(model.ticks(onPage: 1), LessonTickSheet())
    }

    func testWhileHePlaysEachNoteGetsItsTickAndTheTicksStayAfterHeStops() async throws {
        model.play(section)
        XCTAssertEqual(model.ticks(onPage: 1), LessonTickSheet(), "off, so nothing is drawn")
        model.toggleTiming(of: section)
        XCTAssertEqual(model.player.run?.showsTiming, true, "switching it starts the section again with it on")
        let loop = try XCTUnwrap(click.loops.last)
        XCTAssertEqual(model.ticks(onPage: 1).ticks.count, 8)
        XCTAssertEqual(model.ticks(onPage: 1).ticks.compactMap(\.seconds), [])
        await strike(section.notes[0], off: 0.03, on: loop)
        await strike(section.notes[1], off: -0.08, on: loop)
        let ticks = model.ticks(onPage: 1).ticks
        XCTAssertEqual(ticks[0].seconds ?? .nan, 0.03, accuracy: 0.001)
        XCTAssertEqual(ticks[1].seconds ?? .nan, -0.08, accuracy: 0.001)
        XCTAssertEqual(ticks.prefix(2).map(\.band), [.tight, .edge])
        XCTAssertEqual(model.player.green, [section.notes[0].id, section.notes[1].id])
        XCTAssertEqual(model.ticks(onPage: 2), LessonTickSheet())
        model.stop()
        XCTAssertEqual(model.ticks(onPage: 1).ticks.compactMap(\.seconds).count, 2, "for him to read after he stops")
        model.toggleTiming(of: section)
        model.play(section)
        XCTAssertEqual(model.ticks(onPage: 1), LessonTickSheet(), "another run takes them away")
    }

    func testTheLastTimeThroughStaysUntilHePlaysOverItAndThePillSaysHowItWent() async throws {
        model.toggleTiming(of: section)
        model.play(section)
        let loop = try XCTUnwrap(click.loops.last)
        XCTAssertNil(model.timingVerdict)
        for note in section.notes { await strike(note, off: 0.06, on: loop) }
        now = loop.time(ofLoopBeat: loop.length + 1)
        model.player.tick()
        XCTAssertEqual(model.timingVerdict?.text, "late · 60 ms")
        XCTAssertEqual(model.ticks(onPage: 1).ticks.map(\.isFromBefore), Array(repeating: true, count: 8))
        now = loop.time(ofLoopBeat: loop.length + section.notes[1].beat) - 0.02
        keys.send(TimedNote(note: UInt8(section.notes[1].midi), velocity: 80, time: now + 0.004))
        await waitFor { self.model.player.timed?.timing.now.isEmpty == false }
        let ticks = model.ticks(onPage: 1).ticks
        XCTAssertEqual(ticks.prefix(3).map(\.isFromBefore), [true, false, true])
        XCTAssertEqual(ticks[1].seconds ?? .nan, -0.02, accuracy: 0.001)
    }
}
