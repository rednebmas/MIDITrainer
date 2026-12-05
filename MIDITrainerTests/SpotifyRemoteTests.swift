import Combine
import XCTest
@testable import MIDITrainer

@MainActor
private final class FakeSpotifyPlayer: SpotifyPlaying {
    var commands: [SpotifyKey] = []
    var failure: SpotifyFailure?

    func restart() async throws { try run(.restart) }
    func togglePlayPause() async throws { try run(.playPause) }

    private func run(_ key: SpotifyKey) throws {
        commands.append(key)
        if let failure { throw failure }
    }
}

@MainActor
final class SpotifyRemoteTests: XCTestCase {
    private let presses = PassthroughSubject<UInt8, Never>()
    private let player = FakeSpotifyPlayer()
    private let pocket = SpotifyPocket(SpotifyFixtures.tokens())
    private var settings: SettingsStore!
    private var account: SpotifyAccount!
    private var remote: SpotifyRemote!
    private var claimed: [Set<UInt8>] = []
    private var seconds = [0.0, 0.25]

    override func setUp() async throws {
        settings = SettingsStore(defaults: UserDefaults(suiteName: "SpotifyRemoteTests-\(UUID().uuidString)")!)
        account = SpotifyFixtures.account(pocket, SpotifyWire())
        remote = SpotifyRemote(
            account: account, player: player, settings: settings, presses: presses.eraseToAnyPublisher(),
            claim: { [weak self] in self?.claimed.append($0) }, clock: { [weak self] in self?.seconds.removeFirst() ?? 0 }
        )
    }

    private func outcome() async throws -> SpotifyRemote.Outcome {
        for _ in 0..<200 where remote.last == nil { try await Task.sleep(for: .milliseconds(5)) }
        return try XCTUnwrap(remote.last)
    }

    func testAPressOfTheStartKeySendsTheSongBackToItsStart() async throws {
        settings.spotify.restartKey = 21
        presses.send(21)
        let outcome = try await outcome()
        XCTAssertEqual(player.commands, [.restart])
        XCTAssertEqual(outcome, .init(key: .restart, problem: nil, seconds: 0.25))
    }

    func testAPressOfThePlayPauseKeyPausesOrResumes() async throws {
        settings.spotify.playPauseKey = 23
        presses.send(23)
        _ = try await outcome()
        XCTAssertEqual(player.commands, [.playPause])
    }

    func testAKeyWithNoSpotifyJobDoesNothing() async throws {
        settings.spotify.restartKey = 21
        presses.send(60)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(player.commands.isEmpty)
        XCTAssertNil(remote.last)
    }

    func testAPressThatFailedSaysWhy() async throws {
        settings.spotify.playPauseKey = 23
        player.failure = .nothingPlaying
        presses.send(23)
        let outcome = try await outcome()
        XCTAssertEqual(outcome.problem, SpotifyFailure.nothingPlaying.message)
    }

    func testTheKeysAreTakenFromTheNotesOnlyWhileSpotifyIsConnected() {
        settings.spotify.restartKey = 21
        settings.spotify.playPauseKey = 23
        XCTAssertEqual(claimed.last, [21, 23])
        account.disconnect()
        XCTAssertEqual(claimed.last, [], "with no login the keys are notes again")
    }

    func testEveryFailureHasWordsForHim() {
        XCTAssertEqual(SpotifyFailure.signedOut.message, "Connect Spotify again.")
        XCTAssertEqual(SpotifyFailure.nothingPlaying.message, "Nothing is playing on Spotify.")
        XCTAssertEqual(SpotifyFailure.rejected(status: 404, message: "No active device found").message, "Spotify: No active device found")
        XCTAssertEqual(SpotifyFailure.rejected(status: 503, message: nil).message, "Spotify answered 503.")
        XCTAssertEqual(SpotifyFailure.refused("access_denied").message, "Spotify did not sign you in (access_denied).")
    }
}
