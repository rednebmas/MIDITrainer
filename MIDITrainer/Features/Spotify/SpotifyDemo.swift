#if DEBUG
import Combine
import Foundation

/// The Spotify keys in the Simulator, where nobody can sign in to Spotify and no keyboard can be played.
/// Launch with `SPOTIFY_DEMO=21,23`: the app is connected to a Spotify that answers from inside the app, a
/// fifth of a second late, with a song that pauses, resumes and goes back to its start; and a keyboard inside
/// the app strikes those keys in turn, one every four seconds, from five seconds after launch. Nothing is
/// recorded in the Simulator, so each strike stands in for a recorded key and asks what is on.
/// `SPOTIFY_DEMO_NOTHING=1` makes that Spotify have nothing playing. Nothing reaches Spotify, and no login is
/// read or kept.
final class SpotifyDemo {
    private static let firstPress = Duration.seconds(5)
    private static let gap = Duration.seconds(4)
    private static let delay = Duration.milliseconds(200)

    private let demoKeyboard = DemoKeyboard()
    private let hasNothingPlaying: Bool
    private var isPlaying = true
    private var position = 0.0
    private var since = Date()
    private var subscription: AnyCancellable?

    private var positionNow: Double {
        isPlaying ? position + Date().timeIntervalSince(since) : position
    }

    static func remote(keyboard: CoreMIDIAdapter, settings: SettingsStore) -> SpotifyRemote? {
        let environment = ProcessInfo.processInfo.environment
        guard let asked = environment["SPOTIFY_DEMO"] else { return nil }
        let demo = SpotifyDemo(hasNothingPlaying: environment["SPOTIFY_DEMO_NOTHING"] != nil)
        let login = SpotifyTokens(access: "demo", refresh: "demo", expires: .distantFuture)
        let account = SpotifyAccount(clientID: "demo", store: SpotifyTokensInMemory(login), send: demo.answer)
        demo.strike(asked.split(separator: ",").compactMap { UInt8($0) }, on: keyboard)
        let remote = SpotifyRemote(
            account: account, player: SpotifyPlayer(account: account, send: demo.answer), settings: settings,
            presses: keyboard.commandPresses, claim: keyboard.claim(commandKeys:)
        )
        demo.subscription = keyboard.playedNotes.receive(on: DispatchQueue.main)
            .sink { _ in Task { await remote.songs.keyboardPlayed() } }
        return remote
    }

    private init(hasNothingPlaying: Bool) {
        self.hasNothingPlaying = hasNothingPlaying
    }

    private func strike(_ keys: [UInt8], on keyboard: CoreMIDIAdapter) {
        guard !keys.isEmpty else { return }
        Task {
            try? await Task.sleep(for: Self.firstPress)
            demoKeyboard.connect(to: keyboard)
            for press in 0... {
                let key = keys[press % keys.count]
                demoKeyboard.send([0x90, key, 90])
                try? await Task.sleep(for: .milliseconds(100))
                demoKeyboard.send([0x80, key, 0])
                try? await Task.sleep(for: Self.gap)
            }
        }
    }

    private func answer(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await Task.sleep(for: Self.delay)
        let url = request.url!
        var json = ""
        if request.httpMethod == "GET" {
            json = hasNothingPlaying ? "" : song
        } else if url.lastPathComponent == "pause" {
            (position, isPlaying) = (positionNow, false)
        } else if url.lastPathComponent == "play" {
            (since, isPlaying) = (Date(), true)
        } else if url.lastPathComponent == "seek" {
            (position, since) = (0, Date())
        }
        print("[Spotify demo] \(request.httpMethod ?? "") \(url.path)\(url.query.map { "?" + $0 } ?? "")")
        return (Data(json.utf8), HTTPURLResponse(url: url, statusCode: json.isEmpty ? 204 : 200, httpVersion: nil, headerFields: nil)!)
    }

    private var song: String {
        let item = #"{"id":"demo","name":"Demo Song","duration_ms":200000,"artists":[{"name":"Nobody"}]}"#
        return #"{"is_playing":\#(isPlaying),"progress_ms":\#(Int(positionNow * 1000)),"item":\#(item)}"#
    }
}
#endif
