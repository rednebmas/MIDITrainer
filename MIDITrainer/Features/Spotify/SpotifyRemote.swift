import Combine
import Foundation
import SwiftUI

/// The keys of his keyboard that run the song playing on Spotify. It belongs to the app, not to a screen: the
/// keys work in every tab and while another app is in front.
final class SpotifyRemote: ObservableObject {
    /// What the last press of a Spotify key came to: how long Spotify took, and what went wrong if anything did.
    struct Outcome: Equatable {
        let key: SpotifyKey
        let problem: String?
        let seconds: Double

        /// The press as a recording's `spotifyKey` marker says it. The marker is written when Spotify has
        /// answered, `seconds` after the key was struck.
        var captureInfo: [String: String] {
            var info = ["key": key.rawValue, "seconds": String(format: "%.2f", seconds)]
            info["problem"] = problem
            return info
        }
    }

    @Published private(set) var last: Outcome?
    @Published private(set) var signInProblem: String?
    let account: SpotifyAccount
    let songs: SpotifySongWatch

    private let player: SpotifyPlaying
    private let clock: () -> Double
    private var subscriptions: Set<AnyCancellable> = []

    /// `claim` is told which keys are Spotify's whenever that changes, so that nothing hears them as notes.
    init(
        account: SpotifyAccount, player: SpotifyPlaying, settings: SettingsStore, presses: AnyPublisher<UInt8, Never>,
        claim: @escaping (Set<UInt8>) -> Void, clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.account = account
        self.player = player
        self.clock = clock
        songs = SpotifySongWatch(player: player, isConnected: { account.isConnected }, clock: clock)
        account.objectWillChange.merge(with: songs.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &subscriptions)
        presses.receive(on: DispatchQueue.main)
            .compactMap { settings.spotify.action(ofKey: Int($0)) }
            .sink { [weak self] key in Task { await self?.press(key) } }
            .store(in: &subscriptions)
        settings.$spotify.combineLatest(account.$isConnected)
            .map { keys, isConnected in isConnected ? Set(keys.keys.compactMap(UInt8.init(exactly:))) : [] }
            .removeDuplicates()
            .sink(receiveValue: claim)
            .store(in: &subscriptions)
    }

    func press(_ key: SpotifyKey) async {
        let start = clock()
        var problem: String?
        do {
            switch key {
            case .restart: try await player.restart()
            case .playPause: try await player.togglePlayPause()
            }
        } catch {
            problem = Self.words(for: error)
        }
        last = Outcome(key: key, problem: problem, seconds: clock() - start)
        if problem == nil { songs.askAtNextKey() }
    }

    /// Signs him in on Spotify's own page, shown by `browser`. Closing the page is no problem to report.
    func connect(through browser: (URL) async throws -> URL) async {
        do {
            try await account.signIn(through: browser)
            signInProblem = nil
        } catch is CancellationError {
            signInProblem = nil
        } catch {
            signInProblem = Self.words(for: error)
        }
    }

    private static func words(for error: Error) -> String {
        (error as? SpotifyFailure)?.message ?? error.localizedDescription
    }
}

extension SpotifyRemote {
    static let clientIDKey = "SpotifyClientID"

    /// The remote of a build that carries a Spotify client ID. Any other build shows nothing of Spotify: the
    /// client ID is Sam's own Spotify app, which Spotify lets only the few accounts he names sign in to.
    static func live(keyboard: CoreMIDIAdapter, settings: SettingsStore, bundle: Bundle = .main) -> SpotifyRemote? {
        #if DEBUG
        if let demo = SpotifyDemo.remote(keyboard: keyboard, settings: settings) { return demo }
        #endif
        guard let clientID = bundle.object(forInfoDictionaryKey: clientIDKey) as? String, !clientID.isEmpty else { return nil }
        let account = SpotifyAccount(clientID: clientID, store: KeychainSpotifyTokens())
        return SpotifyRemote(
            account: account, player: SpotifyPlayer(account: account), settings: settings,
            presses: keyboard.commandPresses, claim: keyboard.claim(commandKeys:)
        )
    }
}

extension EnvironmentValues {
    @Entry var spotify: SpotifyRemote?
}
