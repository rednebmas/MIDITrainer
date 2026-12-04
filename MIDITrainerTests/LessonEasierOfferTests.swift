import Combine
import XCTest
@testable import MIDITrainer

/// When the page offers an easier way. Bars 1 and 2 are on repeat, at 60 unless a test says, to a click that
/// makes no sound, on a clock the test moves.
@MainActor
final class LessonEasierOfferTests: XCTestCase {
    private let lesson = LessonFixtures.bundle("2026-11-29")
    private let keys = PassthroughSubject<TimedNote, Never>()
    private var now = 100.0
    private var timesThrough = 0
    private var model: LessonPageModel!
    private var settings: SettingsStore!

    /// One staff: a slip into a chord on the One of each bar.
    private var slips: LessonSection { lesson.section("score-1")! }
    /// Two staves: the tune of Silent Night over a bass note on each One.
    private var tune: LessonSection { lesson.section("score-5")! }

    override func setUp() async throws {
        let history = LessonHistoryRepository(db: try Database(path: NSTemporaryDirectory() + "offer_\(UUID().uuidString).sqlite"))
        settings = SettingsStore(defaults: UserDefaults(suiteName: "LessonEasierOfferTests-\(UUID().uuidString)")!)
        model = LessonFixtures.page(
            lesson, history: history, settings: settings, notes: keys.eraseToAnyPublisher(), click: SilentClick(),
            clock: { self.now }
        )
    }

    override func tearDown() async throws {
        model.leave()
    }

    private func repeatFirstTwoBars(of section: LessonSection, at tempo: Int = 60) {
        model.book.set(tempo: tempo, clickOn: true, for: section)
        model.selection = BarSelection(sectionId: section.id, from: 1, to: 2)
        model.play(section)
        timesThrough = 0
    }

    /// Plays the next time through: the notes of `bars` on `staves`, each a hair after its beat as a hand is,
    /// then lets the loop come round. A key ahead of the One would show with the time through before it until
    /// the next tick.
    private func play(bars: ClosedRange<Int>, staves: Set<Int> = [0, 1]) async {
        guard let run = model.player.run, let loop = model.player.loop, let first = run.bars.first else { return XCTFail("nothing plays") }
        let top = loop.firstOne + Double(timesThrough) * loop.length * loop.secondsPerBeat
        let his = run.notes.filter { $0.isTarget && bars.contains($0.bar) && staves.contains($0.staff) }
        for note in his {
            keys.send(TimedNote(note: UInt8(note.midi), velocity: 80, time: top + (note.beat - first.beat) * loop.secondsPerBeat + 0.01))
        }
        for _ in 0..<1000 where model.player.green.count != his.count { await Task.yield() }
        XCTAssertEqual(model.player.green.sorted(), his.map(\.id).sorted(), "time through \(timesThrough + 1)")
        timesThrough += 1
        now = top + loop.length * loop.secondsPerBeat + 0.2
        model.player.tick()
    }

    func testFallingShortTwiceInARowOnBarsOnRepeatOffersALowerTempo() async {
        repeatFirstTwoBars(of: slips)
        await play(bars: 1...1)
        XCTAssertNil(model.offer, "once is not twice")
        await play(bars: 1...1)
        XCTAssertEqual(model.offer?.way, .slower(53))
        XCTAssertEqual(model.offer?.message, "Bar 2 keeps slipping at ♩ 60")
        XCTAssertEqual(model.book.passes(of: slips), [], "bars on repeat still count for nothing else")
    }

    func testACleanTimeThroughTakesTheOfferAway() async {
        repeatFirstTwoBars(of: slips)
        await play(bars: 1...1)
        await play(bars: 1...1)
        await play(bars: 1...2)
        XCTAssertNil(model.offer)
        await play(bars: 1...1)
        XCTAssertNil(model.offer, "the count starts again after a clean one")
    }

    func testTakingTheOfferPlaysTheSameBarsSlower() async {
        repeatFirstTwoBars(of: slips)
        await play(bars: 1...1)
        await play(bars: 1...1)
        model.takeOffer()
        XCTAssertEqual(model.book.tempo(of: slips), 53)
        XCTAssertEqual(model.player.run?.tempo, 53)
        XCTAssertEqual(model.player.run?.selection, BarSelection(sectionId: slips.id, from: 1, to: 2))
        XCTAssertNil(model.offer)
    }

    func testKeepingTheTempoEndsTheOffersUntilHePressesPlayAgain() async {
        repeatFirstTwoBars(of: slips)
        await play(bars: 1...1)
        await play(bars: 1...1)
        model.keepTempo()
        await play(bars: 1...1)
        XCTAssertNil(model.offer)
        repeatFirstTwoBars(of: slips)
        await play(bars: 1...1)
        await play(bars: 1...1)
        XCTAssertNotNil(model.offer)
    }

    func testWithTheOneSilentTheOfferIsToClickItFirst() async {
        settings.lessons.metronome.patterns[4] = [false, true, true, true]
        repeatFirstTwoBars(of: slips)
        await play(bars: 1...1)
        await play(bars: 1...1)
        XCTAssertEqual(model.offer?.way, .clickTheOne)
        XCTAssertEqual(model.offer?.message, "Bar 2 keeps slipping without the One")
        model.takeOffer()
        XCTAssertEqual(model.clickPattern, [true, true, true, true])
        XCTAssertEqual(model.player.run?.tempo, 60, "the tempo stays")
        XCTAssertEqual(model.player.run?.selection, BarSelection(sectionId: slips.id, from: 1, to: 2))
        XCTAssertNil(model.offer)
        await play(bars: 1...1)
        await play(bars: 1...1)
        XCTAssertEqual(model.offer?.way, .slower(53), "with the One clicking, short twice more brings a lower tempo")
    }

    func testAtTheSlowestTheOfferIsOneHandAloneWithNothingToTake() async {
        repeatFirstTwoBars(of: tune, at: 50)
        await play(bars: 1...1)
        await play(bars: 1...1)
        XCTAssertEqual(model.offer?.way, .oneHand)
        XCTAssertEqual(model.offer?.message, "Bar 2 keeps slipping at ♩ 50")
        model.takeOffer()
        XCTAssertEqual(model.player.run?.tempo, 50)
        XCTAssertEqual(model.offer?.way, .oneHand)
    }

    func testOneHandAloneAtTheSlowestIsOfferedNothing() async {
        repeatFirstTwoBars(of: tune, at: 50)
        await play(bars: 1...1, staves: [1])
        await play(bars: 1...1, staves: [1])
        XCTAssertNil(model.offer)
    }

    func testOneHandAlonePlayedCleanIsNotOfferedALowerTempo() async {
        repeatFirstTwoBars(of: tune)
        await play(bars: 1...2, staves: [1])
        await play(bars: 1...2, staves: [1])
        await play(bars: 1...2, staves: [1])
        XCTAssertNil(model.offer, "the left hand alone is asked only for the left hand's notes")
    }

    func testOneHandAloneFallingShortTwiceInARowIsOfferedALowerTempo() async {
        repeatFirstTwoBars(of: tune)
        await play(bars: 1...1, staves: [1])
        XCTAssertNil(model.offer, "once is not twice")
        await play(bars: 1...1, staves: [1])
        XCTAssertEqual(model.offer?.way, .slower(53))
        XCTAssertEqual(model.offer?.message, "Bar 2 keeps slipping at ♩ 60")
        await play(bars: 1...2, staves: [1])
        XCTAssertNil(model.offer, "a clean one with that hand takes it away")
    }

    func testOneHandCleanBetweenTwoShortTimesThroughWithBothDoesNotStartTheCountAgain() async {
        repeatFirstTwoBars(of: tune)
        await play(bars: 1...1)
        await play(bars: 1...2, staves: [1])
        XCTAssertNil(model.offer)
        await play(bars: 1...1)
        XCTAssertEqual(model.offer?.way, .slower(53), "the left hand clean says nothing of the two together")
    }

    func testOnceShortWithEachHandIsNotTwiceWithEither() async {
        repeatFirstTwoBars(of: tune)
        await play(bars: 1...1)
        await play(bars: 1...1, staves: [1])
        XCTAssertNil(model.offer)
    }

    func testATimeThroughHeLeftToStartAgainIsOneHeFellShortIn() async {
        repeatFirstTwoBars(of: slips)
        guard let loop = model.player.loop else { return XCTFail("nothing plays") }
        keys.send(TimedNote(note: 64, velocity: 80, time: loop.firstOne))
        await waitFor { self.model.player.green.count == 1 }
        for midi in [62, 64, 67] {
            keys.send(TimedNote(note: UInt8(midi), velocity: 80, time: loop.firstOne + 4))
        }
        await waitFor { self.model.book.results.compactMap(\.partial).count == 1 }
        XCTAssertNil(model.offer, "the run he left is the first")
        now = loop.firstOne + 12.2
        model.player.tick()
        XCTAssertEqual(model.book.results.compactMap(\.partial).map(\.leftAtBar), [2, nil])
        XCTAssertEqual(model.offer?.way, .slower(53), "then bar 2 of the start he played again went by unplayed")
    }
}
