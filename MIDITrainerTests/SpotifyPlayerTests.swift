import XCTest
@testable import MIDITrainer

@MainActor
final class SpotifyPlayerTests: XCTestCase {
    private let wire = SpotifyWire()
    private var player: SpotifyPlayer!

    override func setUp() async throws {
        let account = SpotifyFixtures.account(SpotifyPocket(SpotifyFixtures.tokens()), wire)
        player = SpotifyPlayer(account: account, send: wire.send)
    }

    func testBackToTheStartSeeksToZeroOnWhicheverDeviceIsPlaying() async throws {
        try await player.restart()
        XCTAssertEqual(wire.lines, ["PUT /v1/me/player/seek?position_ms=0"])
        XCTAssertEqual(wire.requests[0].url?.host, "api.spotify.com")
        XCTAssertEqual(wire.requests[0].value(forHTTPHeaderField: "Authorization"), "Bearer A1")
    }

    func testPlayPausePausesASongThatIsPlaying() async throws {
        wire.answers = [.init(json: #"{"is_playing":true,"progress_ms":4200}"#)]
        try await player.togglePlayPause()
        XCTAssertEqual(wire.lines, ["GET /v1/me/player", "PUT /v1/me/player/pause"])
    }

    func testPlayPauseResumesASongThatIsPaused() async throws {
        wire.answers = [.init(json: #"{"is_playing":false,"progress_ms":4200}"#)]
        try await player.togglePlayPause()
        XCTAssertEqual(wire.lines, ["GET /v1/me/player", "PUT /v1/me/player/play"])
    }

    func testWithNothingOnSpotifyPlayPauseSaysSo() async {
        wire.answers = [.init(status: 204)]
        do {
            try await player.togglePlayPause()
            XCTFail("with nothing on Spotify there is nothing to pause")
        } catch {
            XCTAssertEqual(error as? SpotifyFailure, .nothingPlaying)
        }
        XCTAssertEqual(wire.lines, ["GET /v1/me/player"])
    }

    func testWhatIsPlayingIsReadFromThePlayer() async throws {
        wire.answers = [.init(json: SpotifyFixtures.songJSON)]
        let playback = try await player.playback()
        XCTAssertEqual(playback, SpotifyFixtures.song)
        XCTAssertEqual(wire.lines, ["GET /v1/me/player"])
    }

    func testWithNothingOnSpotifyThereIsNoPlayback() async throws {
        wire.answers = [.init(status: 204)]
        let playback = try await player.playback()
        XCTAssertNil(playback)
    }

    func testATokenSpotifyTurnsDownIsRefreshedAndTheCommandSentAgain() async throws {
        wire.answers = [.init(status: 401), SpotifyFixtures.grant(access: "A2"), .init(status: 204)]
        try await player.restart()
        XCTAssertEqual(wire.lines, ["PUT /v1/me/player/seek?position_ms=0", "POST /api/token", "PUT /v1/me/player/seek?position_ms=0"])
        XCTAssertEqual(wire.requests[2].value(forHTTPHeaderField: "Authorization"), "Bearer A2")
    }

    func testSpotifysOwnWordsAreKeptWhenItRefusesACommand() async {
        wire.answers = [.init(status: 404, json: #"{"error":{"status":404,"message":"Player command failed: No active device found","reason":"NO_ACTIVE_DEVICE"}}"#)]
        do {
            try await player.restart()
            XCTFail("a refused command must throw")
        } catch {
            XCTAssertEqual(error as? SpotifyFailure, .rejected(status: 404, message: "Player command failed: No active device found"))
        }
    }
}
