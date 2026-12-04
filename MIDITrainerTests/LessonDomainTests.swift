import XCTest
@testable import MIDITrainer

final class LessonDomainTests: XCTestCase {
    private func pass(
        clean: Bool, tempo: Int = 80, clickOn: Bool = true, missed: [Int] = [], covered: Int? = nil, muted: [Int] = []
    ) -> LessonPass {
        LessonPass(
            tempo: tempo, clickOn: clickOn, share: clean ? 1 : 0.5, clean: clean, offMs: nil, leadMs: nil, missedBars: missed,
            metronome: muted.isEmpty ? nil : LessonPass.Click(sound: .speaker, mutedBeats: muted, clicksPerBeat: 1, test: .none),
            covered: covered
        )
    }

    private func summary(_ date: String) -> LessonSummary {
        LessonSummary(id: date, date: date, title: date, minutes: 20, pages: 1, hash: "")
    }

    func testARealBundleDecodes() {
        let bundle = LessonFixtures.bundle("2026-11-29")
        XCTAssertEqual(bundle.sections.map(\.id), ["score-1", "score-2", "score-3", "score-4", "score-5"])
        XCTAssertEqual(bundle.pages.count, 3)
        let comping = bundle.section("score-4")
        XCTAssertEqual(comping?.beats, 72)
        XCTAssertEqual(comping?.pages, [1, 2])
        XCTAssertEqual(comping?.notes.filter { !$0.played }.isEmpty, false)
        XCTAssertEqual(comping?.timingWindow, 0.1)
        XCTAssertEqual(bundle.timers.map(\.id), ["free-play"])
        XCTAssertEqual(bundle.section(after: "score-1")?.name, "Key of G")
    }

    func testASectionCarriesItsTimingWindowAndOlderBundlesGetTheUsualOne() throws {
        let url = Bundle(for: LessonDomainTests.self).url(forResource: "lesson-2026-11-29", withExtension: "json")!
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var sections = try XCTUnwrap(json["sections"] as? [[String: Any]])
        XCTAssertEqual(sections[0]["window"] as? Double, 0.1)
        sections[0]["window"] = 0.06
        sections[1]["window"] = nil
        json["sections"] = sections
        let bundle = try JSONDecoder().decode(LessonBundle.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(bundle.sections[0].timingWindow, 0.06)
        XCTAssertNil(bundle.sections[1].window)
        XCTAssertEqual(bundle.sections[1].timingWindow, 0.1)
    }

    func testAStepCheckedByAScriptNamesIt() {
        let step = LessonFixtures.bundle("2026-12-07").section("step-2")
        XCTAssertEqual(step?.verifier.script, "verifiers/land-on-beat-one.js")
        XCTAssertEqual(step?.bars.count, 8)
    }

    func testDotsCountCleanPassesAtTheTempoHeIsOn() {
        let passes = [pass(clean: true, tempo: 72), pass(clean: true, tempo: 72), pass(clean: false), pass(clean: true)]
        let requirement = LessonSection.Requirement(cleanPasses: 2, share: 0.9)
        XCTAssertTrue(SectionProgress(passes: passes, tempo: 72, requirement: requirement).isPassed)
        let raised = SectionProgress(passes: passes, tempo: 80, requirement: requirement)
        XCTAssertEqual(raised.filled, 1)
        XCTAssertFalse(raised.isPassed)
        XCTAssertEqual(SectionProgress(passes: passes, tempo: 90, requirement: requirement).filled, 0)
    }

    func testAPassWithTheClickOffFillsNoDotBecauseNothingHeldItToTheTempo() {
        let passes = [pass(clean: true, tempo: 72), pass(clean: true, tempo: 72, clickOn: false), pass(clean: true, tempo: 72, clickOn: false)]
        let requirement = LessonSection.Requirement(cleanPasses: 2, share: 0.9)
        let progress = SectionProgress(passes: passes, tempo: 72, requirement: requirement)
        XCTAssertEqual(progress.filled, 1)
        XCTAssertFalse(progress.isPassed)
    }

    func testWhereHeReadsAheadDotsCountCleanPassesWithAsManyBeatsCoveredAsHeHasSet() {
        let passes = [pass(clean: true, covered: 2), pass(clean: true, covered: 2), pass(clean: true, covered: 3), pass(clean: false, covered: 3)]
        let requirement = LessonSection.Requirement(cleanPasses: 2, share: 0.9)
        XCTAssertTrue(SectionProgress(passes: passes, tempo: 80, covered: 2, requirement: requirement).isPassed)
        let raised = SectionProgress(passes: passes, tempo: 80, covered: 3, requirement: requirement)
        XCTAssertEqual(raised.filled, 1, "covering another beat empties the dots, and the passes stay")
        XCTAssertEqual(SectionProgress(passes: passes, tempo: 80, covered: 0, requirement: requirement).filled, 0)
        XCTAssertEqual(SectionProgress(passes: passes, tempo: 80, requirement: requirement).filled, 0)
    }

    func testAPassSaysHowManyBeatsWereCoveredOnlyWhereHeReadsAhead() throws {
        let covered = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pass(clean: true, covered: 3))) as? [String: Any])
        XCTAssertEqual(covered["covered"] as? Int, 3)
        let none = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pass(clean: true, covered: 0))) as? [String: Any])
        XCTAssertEqual(none["covered"] as? Int, 0, "he read ahead with nothing covered")
        let plain = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pass(clean: true))) as? [String: Any])
        XCTAssertNil(plain["covered"])
        let older = try JSONDecoder().decode(LessonPass.self, from: Data(#"{"tempo":60,"clickOn":true,"share":1,"clean":true,"missedBars":[]}"#.utf8))
        XCTAssertNil(older.covered)
    }

    func testFallingShortTwiceInARowOffersAnEighthSlower() {
        func offer(_ passes: [LessonPass], at tempo: Int) -> EasierOffer? {
            EasierOffer(recent: passes.map { tried($0, hands: [0, 1]) }, tempo: tempo)
        }
        let short = [pass(clean: false, tempo: 62, missed: [3, 8]), pass(clean: false, tempo: 62, missed: [8, 12])]
        let offered = offer([pass(clean: true, tempo: 62)] + short, at: 62)
        XCTAssertEqual(offered?.way, .slower(54))
        XCTAssertEqual(offered?.message, "Bar 8 keeps slipping at ♩ 62")
        XCTAssertEqual(offer([pass(clean: false, tempo: 60), pass(clean: false, tempo: 60)], at: 60)?.way, .slower(53))
        XCTAssertNil(offer(Array(short.dropFirst()), at: 62), "once is not twice")
        XCTAssertNil(offer(short + [pass(clean: true, tempo: 62)], at: 62), "a clean one ends it")
        XCTAssertNil(offer([pass(clean: false, tempo: 66), short[1]], at: 62), "not at this tempo")
        XCTAssertNil(offer(short.map { _ in pass(clean: false, tempo: 62, clickOn: false) }, at: 62))
    }

    func testTheOfferIsTheOneFirstThenSlowerDownTo50ThenOneHandAlone() {
        func offer(at tempo: Int, muted: [Int] = [], hands: Set<Int> = [0, 1]) -> EasierOffer? {
            let short = pass(clean: false, tempo: tempo, missed: [5], muted: muted)
            return EasierOffer(recent: [tried(short, hands: hands), tried(short, hands: hands)], tempo: tempo)
        }
        XCTAssertEqual(offer(at: 64, muted: [1])?.way, .clickTheOne)
        XCTAssertEqual(offer(at: 64, muted: [1])?.message, "Bar 5 keeps slipping without the One")
        XCTAssertEqual(offer(at: 50, muted: [1])?.way, .clickTheOne, "the One comes first at any tempo")
        XCTAssertEqual(offer(at: 64, muted: [3])?.way, .slower(56), "another beat silent is his to put back")
        XCTAssertEqual(offer(at: 56)?.way, .slower(50), "an eighth below 56 is 49, under the slowest")
        XCTAssertEqual(offer(at: 54)?.way, .slower(50))
        XCTAssertEqual(offer(at: 50)?.way, .oneHand)
        XCTAssertEqual(offer(at: 50)?.message, "Bar 5 keeps slipping at ♩ 50")
        XCTAssertEqual(offer(at: 44)?.way, .oneHand, "a lesson that opens under the slowest goes no lower")
        XCTAssertNil(offer(at: 50, hands: [1]), "one hand alone already")
    }

    func testTheOfferWeighsTheTriesWithTheHandsOfTheLastOne() {
        let (short, clean) = (pass(clean: false, tempo: 60, missed: [2]), pass(clean: true, tempo: 60))
        let (both, left): (Set<Int>, Set<Int>) = ([0, 1], [1])
        func offer(_ tries: [(LessonPass, Set<Int>)]) -> EasierOffer? {
            EasierOffer(recent: tries.map { tried($0.0, hands: $0.1) }, tempo: 60)
        }
        XCTAssertEqual(offer([(short, left), (short, left)])?.way, .slower(53), "the left hand alone, short twice")
        XCTAssertNil(offer([(short, both), (short, left)]), "once with each is not twice with either")
        XCTAssertEqual(offer([(short, both), (clean, left), (short, both)])?.way, .slower(53), "the left hand clean says nothing of both")
        XCTAssertNil(offer([(short, both), (short, both), (clean, left)]), "and he is on the left hand now, which is clean")
        XCTAssertNil(offer([(short, left), (short, left), (clean, both)]))
    }

    private func tried(_ pass: LessonPass, hands: Set<Int>) -> EasierOffer.Try {
        EasierOffer.Try(hands: HandsPlayed(staves: hands), pass: pass)
    }

    func testTheHandsHePlayedAreWorkedOutFromTheKeysHeStruck() {
        let notes = [
            LessonFixtures.note("e", 64, 0, 1), LessonFixtures.note("g", 67, 1, 1), LessonFixtures.note("c", 48, 0, 1, staff: 1),
            LessonFixtures.note("sung", 72, 0, 1, played: false, staff: 2)
        ]
        func hands(_ played: [(Int, Double?)]) -> Set<Int>? {
            HandsPlayed(LessonFixtures.take(notes, played))?.staves
        }
        XCTAssertEqual(hands([(64, 0), (48, 0)]), [0, 1], "a note short, with both hands in")
        XCTAssertEqual(hands([(48, 0)]), [1], "the left hand alone")
        XCTAssertEqual(hands([(64, 0), (67, 1)]), [0], "the right hand alone")
        XCTAssertEqual(hands([(64, 0), (67, 1), (47, 0)]), [0, 1], "a hand that played and got nothing right is in")
        XCTAssertNil(hands([]), "no key is no try")
        XCTAssertNil(hands([(56, 0)]), "a key as near one hand as the other cannot be placed")
    }

    func testAStrayKeyDoesNotBringAHandIn() {
        let right = (0..<6).map { LessonFixtures.note("r\($0)", 72 + $0, Double($0), 1) }
        let left = (0..<6).map { LessonFixtures.note("l\($0)", 48 + $0, Double($0), 1, staff: 1) }
        let played = right.map { ($0.midi, Optional($0.beat)) }
        XCTAssertEqual(HandsPlayed(LessonFixtures.take(right + left, played + [(50, 3)]))?.staves, [0])
        XCTAssertEqual(HandsPlayed(LessonFixtures.take(right + left, played + [(50, 2), (51, 3)]))?.staves, [0, 1])
    }

    func testATimeThroughIsAskedOnlyForTheHandsHePlayed() {
        let notes = [
            LessonFixtures.note("e", 64, 0, 1), LessonFixtures.note("g", 67, 4, 2),
            LessonFixtures.note("c", 48, 0, 1, staff: 1), LessonFixtures.note("f", 53, 4, 2, staff: 1)
        ]
        func asked(_ played: [(Int, Double?)]) -> LessonVerdict? {
            let take = LessonFixtures.take(notes, played)
            let pass = JudgedPass(take: take, verdict: WrittenNotesVerifier().verify(take))
            return HandsPlayed(take)?.verdict(of: pass)
        }
        XCTAssertEqual(asked([(48, 0), (53, 4)])?.share, 1, "the left hand alone, every note of it")
        XCTAssertEqual(asked([(48, 0), (53, 4)])?.missedBars, [])
        XCTAssertEqual(asked([(48, 0)])?.share, 0.5)
        XCTAssertEqual(asked([(48, 0)])?.missedBars, [2])
        XCTAssertEqual(asked([(64, 0), (48, 0), (53, 4)])?.share, 0.75, "both hands in, so every note is asked")
    }

    func testEveryNthCleanPassInARowIsMarkedAndAShortOneStartsAgain() {
        var streak = CleanStreak()
        XCTAssertEqual([true, true, true, true, true, true].map { streak.take(clean: $0, goal: 3) }, [nil, nil, 3, nil, nil, 6])
        XCTAssertEqual([false, true, true, false, true, true, true].map { streak.take(clean: $0, goal: 3) }, [nil, nil, nil, nil, nil, nil, 3])
        var every = CleanStreak()
        XCTAssertEqual([true, true, false, true].map { every.take(clean: $0, goal: 1) }, [1, 2, nil, 1])
        var unmarked = CleanStreak()
        XCTAssertNil(unmarked.take(clean: true, goal: 0), "0 marks none")
        XCTAssertEqual(CleanStreak.Mark(count: 3, name: "bars 1 to 2").title, "3 in a row")
        XCTAssertEqual(CleanStreak.Mark(count: 1, name: "Minor section").title, "Clean pass")
    }

    func testAStreakCountsATimeThroughOnTheHandsHePlayedAndOtherHandsStartItAgain() {
        let (clean, short) = (pass(clean: true, tempo: 56), pass(clean: false, tempo: 56))
        let (both, left): (Set<Int>, Set<Int>) = ([0, 1], [1])
        var streak = CleanStreak()
        let marks = [(clean, left), (clean, left), (clean, left)].map { streak.take(tried($0.0, hands: $0.1), goal: 3) }
        XCTAssertEqual(marks, [nil, nil, 3], "the left hand alone, clean three times")
        var mixed = CleanStreak()
        let mixedMarks = [(clean, left), (clean, left), (clean, both), (clean, both), (clean, both)]
            .map { mixed.take(tried($0.0, hands: $0.1), goal: 3) }
        XCTAssertEqual(mixedMarks, [nil, nil, nil, nil, 3], "both hands start a row of their own")
        XCTAssertNil(mixed.take(tried(short, hands: left), goal: 1))
        XCTAssertEqual(mixed.count, 0)
        XCTAssertNil(mixed.take(nil, goal: 1), "nothing he struck could be placed")
    }

    func testTheDotsOnRepeatFillWithTheStreakAndStayFullUntilTheNextCleanPass() {
        var streak = CleanStreak()
        var dots: [Int] = []
        for clean in [true, true, true, true, false, true] {
            _ = streak.take(clean: clean, goal: 3)
            dots.append(streak.dots(goal: 3).filled)
        }
        XCTAssertEqual(dots, [1, 2, 3, 1, 0, 1])
        XCTAssertEqual(CleanStreak().dots(goal: 3).needed, 3)
        var full = CleanStreak()
        (0..<3).forEach { _ in _ = full.take(clean: true, goal: 3) }
        XCTAssertTrue(full.dots(goal: 3).isPassed)
    }

    func testClockShowsHoursOnlyOnceThereIsOne() {
        XCTAssertEqual(LessonTime.clock(612), "10:12")
        XCTAssertEqual(LessonTime.clock(0), "0:00")
        XCTAssertEqual(LessonTime.clock(3600 + 5 * 60 + 40), "1:05:40")
        XCTAssertEqual(LessonTime.minutes(28 * 60 + 20), "28 min")
    }

    func testALinkNamesItsNight() {
        XCTAssertEqual(LessonLink.lessonId(in: URL(string: "miditrainer://lesson/2026-11-29")!), "2026-11-29")
        XCTAssertEqual(LessonLink.lessonId(in: URL(string: "https://mflash-api.riker.tech/lessons/open/2026-12-07")!), "2026-12-07")
        XCTAssertNil(LessonLink.lessonId(in: URL(string: "miditrainer://lesson/tonight")!))
        XCTAssertNil(LessonLink.lessonId(in: URL(string: "https://mflash-api.riker.tech/lessons/2026-12-07")!))
    }

    func testTheShelfPutsTonightOnTop() {
        let lessons = ["2026-11-28", "2026-11-29", "2026-11-30", "2026-12-02"].map(summary)
        let shelf = LessonShelf(lessons: lessons, today: "2026-11-29")
        XCTAssertEqual(shelf.featured?.id, "2026-11-29")
        XCTAssertTrue(shelf.isTonight)
        XCTAssertEqual(shelf.comingUp.map(\.id), ["2026-11-30", "2026-12-02"])
        XCTAssertEqual(shelf.earlier.map(\.id), ["2026-11-28"])
    }

    func testWithNoLessonTonightTheNextOneLeads() {
        let shelf = LessonShelf(lessons: ["2026-11-28", "2026-12-02", "2026-12-04"].map(summary), today: "2026-12-01")
        XCTAssertEqual(shelf.featured?.id, "2026-12-02")
        XCTAssertFalse(shelf.isTonight)
        XCTAssertEqual(shelf.comingUp.map(\.id), ["2026-12-04"])
        XCTAssertEqual(LessonShelf(lessons: [summary("2026-11-28")], today: "2026-12-01").featured?.id, "2026-11-28")
    }

    func testBarsOnRepeatSnapToWholeBarsLineByLine() {
        let section = LessonFixtures.bundle("2026-11-29").section("score-4")!
        let selection = BarSelection(sectionId: section.id, from: 6, to: 3)
        XCTAssertEqual(selection.label, "bars 3 to 6")
        XCTAssertEqual(selection.bars(of: section).map(\.number), [3, 4, 5, 6])
        XCTAssertEqual(selection.rects(of: section, onPage: 1).count, 1)
        XCTAssertEqual(selection.rects(of: section, onPage: 2).count, 1)
        XCTAssertEqual(BarSelection(sectionId: section.id, from: 2, to: 2).label, "bar 2")
    }

    func testTheSpotlightKeepsToItsOwnLineAndAdjacentLinesJoin() throws {
        let section = try XCTUnwrap(LessonFixtures.bundle("2026-11-29").section("score-4"))
        let spotlight = { (from: Int, to: Int) in BarSelection(sectionId: section.id, from: from, to: to).spotlight(of: section, onPage: 2) }
        let windows = spotlight(7, 10)
        XCTAssertEqual(windows.count, 2)
        XCTAssertEqual(windows[0].maxY, windows[1].y, accuracy: 1e-9)
        let bar9 = try XCTUnwrap(section.bar(numbered: 9))
        let ownMusic = max(bar9.rect.maxY, try XCTUnwrap(section.notes.filter { (9...12).contains($0.bar) }.map(\.rect.maxY).max()))
        XCTAssertGreaterThan(windows[1].maxY, ownMusic)
        XCTAssertLessThan(windows[1].maxY, ownMusic + section.staffHeight / 2, "what is over the next line, like its section label, stays dim")
        XCTAssertEqual(try XCTUnwrap(spotlight(13, 13).first).y, windows[1].maxY, accuracy: 1e-9, "the next line is lit from where this one stops")
        XCTAssertTrue(BarSelection(sectionId: section.id, from: 7, to: 10).spotlight(of: section, onPage: 1).isEmpty)
    }

    func testWhereBarsRunOnToTheNextLineTheEndsOfBothLinesAreLit() throws {
        let section = try XCTUnwrap(LessonFixtures.bundle("2026-11-29").section("score-4"))
        let spotlight = { (from: Int, to: Int, page: Int) in BarSelection(sectionId: section.id, from: from, to: to).spotlight(of: section, onPage: page) }
        let bar = { (number: Int) in try XCTUnwrap(section.bar(numbered: number)).rect }
        let lines = spotlight(7, 10, 2)
        XCTAssertEqual(lines[0].x, try bar(7).x, accuracy: 1e-9, "the window stops at the repeat sign that opens the bars")
        XCTAssertGreaterThan(lines[0].maxX, try bar(8).maxX + section.noteHeadWidth, "the bar line that closes the line, which no bar's rect takes in")
        XCTAssertLessThan(lines[1].x, try bar(9).x - section.noteHeadWidth, "the next line's bar number and brace, before its staff")
        XCTAssertEqual(lines[1].maxX, try bar(10).maxX, accuracy: 1e-9, "and at the sign that closes them")
        let oneLine = try XCTUnwrap(spotlight(5, 8, 2).first)
        XCTAssertLessThan(oneLine.x, try bar(5).x, "bars that open a line take in the line that starts its staff, drawn just before them")
        XCTAssertGreaterThan(oneLine.x, try bar(5).x - section.noteHeadWidth / 4, "and nothing of the brace before it")
        XCTAssertEqual(oneLine.maxX, try bar(8).maxX, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(spotlight(6, 7, 2).first).x, try bar(6).x, accuracy: 1e-9, "inside a line the window starts on the bar line")
        XCTAssertGreaterThan(try XCTUnwrap(spotlight(3, 6, 1).first).maxX, try bar(4).maxX, "bars that run on to the next page")
        XCTAssertLessThan(try XCTUnwrap(spotlight(3, 6, 2).first).x, try bar(5).x, "and come from the page before")
    }

    func testTheFirstLineOnAPageIsLitOverItsChordSymbols() throws {
        let section = try XCTUnwrap(LessonFixtures.bundle("2026-11-29").section("score-4"))
        let bar5 = try XCTUnwrap(section.bar(numbered: 5))
        let window = try XCTUnwrap(BarSelection(sectionId: section.id, from: 5, to: 5).spotlight(of: section, onPage: 2).first)
        XCTAssertLessThanOrEqual(window.y, bar5.rect.y - section.staffHeight)
        XCTAssertGreaterThan(window.y, bar5.rect.y - (section.lineGap ?? 0))
    }

    func testMusicOnOneLineIsLitOverItsChordSymbolsAndJustUnderItsNotes() throws {
        let section = try XCTUnwrap(LessonFixtures.bundle("2026-11-29").section("score-1"))
        let bar = try XCTUnwrap(section.bar(numbered: 2))
        let window = try XCTUnwrap(BarSelection(sectionId: section.id, from: 2, to: 2).spotlight(of: section, onPage: 1).first)
        XCTAssertLessThanOrEqual(window.y, bar.rect.y - section.staffHeight)
        let ownMusic = max(bar.rect.maxY, try XCTUnwrap(section.notes.map(\.rect.maxY).max()))
        XCTAssertGreaterThan(window.maxY, ownMusic)
        XCTAssertLessThan(window.maxY, ownMusic + section.staffHeight / 2)
    }

    func testAResultCarriesItsPassAsText() {
        let result = LessonResult(kind: .pass, lessonId: "2026-11-29", targetId: "score-1", at: Date(), device: "iPad", pass(clean: true))
        XCTAssertEqual(result.pass?.tempo, 80)
        XCTAssertNil(result.stretch)
    }

    func testEachLessonKeyHasOneJobAndOneKeyCannotDoTwo() {
        var settings = LessonSettings()
        XCTAssertNil(settings.action(ofKey: 21), "no key is mapped until he maps one")
        settings.fasterKey = 23
        settings.slowerKey = 21
        settings.playKey = 22
        XCTAssertEqual(settings.action(ofKey: 23), .faster)
        XCTAssertEqual(settings.action(ofKey: 21), .slower)
        XCTAssertEqual(settings.action(ofKey: 22), .play)
        XCTAssertNil(settings.action(ofKey: 60), "any other key is a note")
        settings.slowerKey = 23
        XCTAssertNil(settings.fasterKey)
        XCTAssertEqual(settings.action(ofKey: 23), .slower)
        settings.playKey = 23
        XCTAssertNil(settings.slowerKey)
        XCTAssertEqual(settings.action(ofKey: 23), .play)
        XCTAssertNil(settings.action(ofKey: 22))
    }

    func testThePageTurnsABeatEarlyUntilHeChooses() throws {
        var settings = LessonSettings()
        XCTAssertEqual(settings.pageTurnLead, 1)
        settings.pageTurnLead = 4
        XCTAssertEqual(try JSONDecoder().decode(LessonSettings.self, from: JSONEncoder().encode(settings)).pageTurnLead, 4)
    }

    func testAStreakOfThreeIsMarkedUntilHeChooses() throws {
        var settings = LessonSettings()
        XCTAssertEqual(settings.streakGoal, 3)
        let saved = try JSONEncoder().encode(settings)
        XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("streak"), "nothing is stored until he chooses")
        XCTAssertEqual(try JSONDecoder().decode(LessonSettings.self, from: saved), settings, "settings saved before streaks still load")
        settings.streakGoal = 5
        XCTAssertEqual(try JSONDecoder().decode(LessonSettings.self, from: JSONEncoder().encode(settings)).streakGoal, 5)
    }

    func testSettingsSavedBeforeTheTempoKeysStillLoad() throws {
        var old = LessonSettings()
        old.oneKey = 99
        let saved = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("fasterKey"), "an unset key is not stored")
        XCTAssertEqual(try JSONDecoder().decode(LessonSettings.self, from: saved), old)
        old.fasterKey = 108
        old.playKey = 106
        let decoded = try JSONDecoder().decode(LessonSettings.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(decoded.fasterKey, 108)
        XCTAssertEqual(decoded.playKey, 106)
    }
}
