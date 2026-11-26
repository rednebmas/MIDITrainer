import XCTest
@testable import MIDITrainer

final class CardsDeckStatsTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()

    private var now: Date { date(2026, 11, 25, 12) }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func stats(
        numCards: Int = 10,
        lastAttempts: [String: Date] = [:],
        median: Double? = nil,
        history: [(Double, Date)] = [],
        hidden: [String] = []
    ) -> CardsDeckStats {
        CardsDeckStats(
            numCards: numCards,
            statsByCardId: lastAttempts.mapValues { CardsDeckStats.CardStats(lastAttemptedAt: $0) },
            stats: CardsDeckStats.UserStats(
                medianTimeTaken: median,
                medianHistory: history.map { CardsDeckStats.MedianPoint(median: $0.0, date: $0.1) },
                hiddenCardIds: hidden
            )
        )
    }

    private func summary(_ stats: CardsDeckStats) -> CardsDeckSummary {
        CardsDeckSummary(stats, now: now, calendar: calendar)
    }

    func testNewCardsExcludeAttemptedAndHiddenCardsCountedOnce() {
        let played = date(2026, 11, 20, 9)
        let result = summary(stats(numCards: 10, lastAttempts: ["a": played, "b": played], hidden: ["b", "c"]))
        XCTAssertEqual(result.newCards, 7)
    }

    func testNewCardsNeverGoBelowZero() {
        let played = date(2026, 11, 20, 9)
        let result = summary(stats(numCards: 1, lastAttempts: ["a": played, "b": played], hidden: ["c"]))
        XCTAssertEqual(result.newCards, 0)
    }

    func testNeverPlayedDeck() {
        let result = summary(CardsDeckStats(numCards: 16, statsByCardId: [:], stats: nil))
        XCTAssertEqual(result.cardCount, 16)
        XCTAssertEqual(result.newCards, 16)
        XCTAssertNil(result.lastPlayed)
        XCTAssertFalse(result.playedToday)
        XCTAssertNil(result.secondsPerCard)
        XCTAssertNil(result.secondsFasterThisWeek)
    }

    func testLastPlayedIsTheLatestAttemptAndCountsAsToday() {
        let earlier = date(2026, 11, 22, 18)
        let latest = date(2026, 11, 25, 7)
        let result = summary(stats(lastAttempts: ["a": earlier, "b": latest]))
        XCTAssertEqual(result.lastPlayed, latest)
        XCTAssertTrue(result.playedToday)
    }

    func testPlayedLateYesterdayIsNotToday() {
        let result = summary(stats(lastAttempts: ["a": date(2026, 11, 24, 23)]))
        XCTAssertFalse(result.playedToday)
    }

    func testZeroMedianMeansNoPace() {
        XCTAssertNil(summary(stats(median: 0)).secondsPerCard)
        XCTAssertEqual(summary(stats(median: 3.1)).secondsPerCard, 3.1)
    }

    func testFasterThisWeekComparesWithTheMedianInEffectAWeekAgo() {
        let history = [(4.0, date(2026, 11, 1, 9)), (3.5, date(2026, 11, 17, 9)), (3.3, date(2026, 11, 21, 9))]
        let result = summary(stats(median: 3.1, history: history))
        XCTAssertEqual(result.secondsFasterThisWeek, 0.4)
    }

    func testSlowerOrUnchangedThisWeekShowsNothing() {
        let history = [(2.8, date(2026, 11, 15, 9))]
        XCTAssertNil(summary(stats(median: 3.1, history: history)).secondsFasterThisWeek)
        XCTAssertNil(summary(stats(median: 2.8, history: history)).secondsFasterThisWeek)
    }

    func testNoHistoryFromAWeekAgoShowsNothing() {
        let history = [(5.0, date(2026, 11, 20, 9))]
        XCTAssertNil(summary(stats(median: 3.1, history: history)).secondsFasterThisWeek)
    }

    func testDecodesServerResponse() throws {
        let json = """
        {"numCards": 5,
         "statsByCardId": {
           "c1": {"attempts": 3, "lastAttemptedAt": "2026-11-25T18:30:00.000Z", "timeStudyingPerDay": {"11/25/2026": 4.2}},
           "c2": {"attempts": 1, "lastAttemptedAt": "2026-11-20T18:30:00.000Z", "timeStudyingPerDay": {}}
         },
         "stats": {"_id": "s", "userId": "u", "deckId": "d", "attempts": {"c1": 2.1}, "medianTimeTaken": 3.1,
           "medianHistory": [
             {"median": 3.6, "date": "2026-11-10T12:00:00.000Z"},
             {"median": 3.5, "date": "2026-11-17T12:00:00.000Z"},
             {"median": 3.1, "date": "2026-11-24T12:00:00.000Z"}
           ],
           "hiddenCardIds": ["c2", "c3"], "reviews": {}, "recallClock": 4, "createdAt": "2026-11-01T00:00:00.000Z", "__v": 0}}
        """
        let decoded = try CardsAPIClient.decoder.decode(CardsDeckStats.self, from: Data(json.utf8))
        let result = summary(decoded)
        XCTAssertEqual(result.newCards, 2)
        XCTAssertTrue(result.playedToday)
        XCTAssertEqual(result.secondsPerCard, 3.1)
        XCTAssertEqual(result.secondsFasterThisWeek, 0.4)
    }

    func testDecodesDeckWithoutUserStats() throws {
        let json = #"{"numCards": 12, "statsByCardId": {}, "stats": null}"#
        let decoded = try CardsAPIClient.decoder.decode(CardsDeckStats.self, from: Data(json.utf8))
        XCTAssertEqual(summary(decoded).newCards, 12)
    }

    func testStreakHoldsThroughYesterdayAndBreaksAfter() {
        let streak = { (last: String?) in
            CardsUserStats(currentStreak: 9, lastActivityDate: last).streak(now: self.now, calendar: self.calendar)
        }
        XCTAssertEqual(streak("2026-11-25"), 9)
        XCTAssertEqual(streak("2026-11-24"), 9)
        XCTAssertEqual(streak("2026-11-23"), 0)
        XCTAssertEqual(streak(nil), 0)
    }

    func testShelfFollowsCourseOrder() {
        let course = CardsCourse(id: "c", name: "Jazz", deckIDs: ["b", "a"])
        let shelf = CardsShelf(course: course, decks: [deck("a"), deck("b")])
        XCTAssertEqual(shelf.decks.map(\.id), ["b", "a"])
    }

    func testTurntableWaitsForStatsThenPicksMostRecentlyPlayed() {
        var crate = CardsCrate()
        let course = CardsCourse(id: "c", name: "Jazz", deckIDs: ["a", "b", "c"])
        crate.shelves = [CardsShelf(course: course, decks: [deck("a"), deck("b"), deck("c")])]
        crate.summaries["a"] = summary(stats(lastAttempts: ["x": date(2026, 11, 20, 9)]))
        crate.summaries["b"] = summary(stats(lastAttempts: ["x": date(2026, 11, 24, 9)]))
        XCTAssertNil(crate.turntable)
        crate.summariesLoaded = true
        XCTAssertEqual(crate.turntable?.deck.id, "b")
        XCTAssertEqual(crate.turntable?.course.name, "Jazz")
    }

    func testTurntableFallsBackToFirstDeckWhenNothingPlayed() {
        var crate = CardsCrate()
        crate.shelves = [CardsShelf(course: CardsCourse(id: "c", name: "Jazz", deckIDs: []), decks: [deck("a"), deck("b")])]
        crate.summariesLoaded = true
        XCTAssertEqual(crate.turntable?.deck.id, "a")
    }

    private func deck(_ id: String) -> CardsDeck {
        CardsDeck(id: id, name: id, section: nil, cardCount: nil)
    }
}
