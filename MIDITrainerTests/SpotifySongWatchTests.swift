import XCTest
@testable import MIDITrainer

@MainActor
final class SpotifySongWatchTests: XCTestCase {
    private let player = FakeSpotifyPlayer()
    private var isConnected = true
    private var now = 100.0
    private var watch: SpotifySongWatch!

    override func setUp() async throws {
        player.playback = SpotifyFixtures.song
        player.whileAnswering = { [weak self] in self?.now += 0.2 }
        watch = SpotifySongWatch(player: player, isConnected: { [weak self] in self?.isConnected ?? false }, clock: { [weak self] in self?.now ?? 0 })
    }

    func testAKeyHePlaysAsksSpotifyWhatIsOn() async {
        await watch.keyboardPlayed()
        XCTAssertEqual(player.asked, 1)
        XCTAssertEqual(watch.last?.playback, SpotifyFixtures.song)
        XCTAssertEqual(watch.last?.seconds ?? 0, 0.2, accuracy: 0.001)
    }

    func testSpotifyIsAskedAgainOnlyWhenTheLastAskingIsFifteenSecondsOld() async {
        await watch.keyboardPlayed()
        now += 14
        await watch.keyboardPlayed()
        XCTAssertEqual(player.asked, 1)
        now += 1
        await watch.keyboardPlayed()
        XCTAssertEqual(player.asked, 2)
    }

    func testAfterASpotifyKeyTheNextKeyAsksAtOnce() async {
        await watch.keyboardPlayed()
        watch.askAtNextKey()
        await watch.keyboardPlayed()
        XCTAssertEqual(player.asked, 2)
    }

    func testWithNothingOnSpotifyTheReadingSaysSo() async {
        player.playback = nil
        await watch.keyboardPlayed()
        XCTAssertEqual(watch.last, .init(playback: nil, seconds: watch.last?.seconds ?? -1))
    }

    func testWithSpotifyDisconnectedNothingIsAsked() async {
        isConnected = false
        await watch.keyboardPlayed()
        XCTAssertEqual(player.asked, 0)
        XCTAssertNil(watch.last)
    }

    func testAnAskingSpotifyTurnsDownLeavesNoReadingAndWaitsItsTurn() async {
        player.failure = .rejected(status: 429, message: nil)
        await watch.keyboardPlayed()
        await watch.keyboardPlayed()
        XCTAssertEqual(player.asked, 1)
        XCTAssertNil(watch.last)
    }
}
