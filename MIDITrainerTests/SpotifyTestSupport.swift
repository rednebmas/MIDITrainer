import Combine
import Foundation
import XCTest
@testable import MIDITrainer

/// Stands in for Spotify's servers: keeps every request and answers each with the next answer in line.
@MainActor
final class SpotifyWire {
    struct Answer {
        var status = 200
        var json = ""
    }

    private(set) var requests: [URLRequest] = []
    var answers: [Answer] = []

    var send: SpotifyTransport {
        { request in
            self.requests.append(request)
            let answer = self.answers.isEmpty ? Answer(status: 204) : self.answers.removeFirst()
            let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
            return (Data(answer.json.utf8), response)
        }
    }

    /// What each request was, as "PUT /v1/me/player/seek?position_ms=0".
    var lines: [String] {
        requests.map { request in
            let url = request.url!
            return "\(request.httpMethod ?? "GET") \(url.path)\(url.query.map { "?" + $0 } ?? "")"
        }
    }

    func form(_ index: Int) -> [String: String] {
        var components = URLComponents()
        components.percentEncodedQuery = requests[index].httpBody.map { String(decoding: $0, as: UTF8.self) }
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }
}

typealias SpotifyPocket = SpotifyTokensInMemory

@MainActor
final class FakeSpotifyPlayer: SpotifyPlaying {
    var commands: [SpotifyKey] = []
    var failure: SpotifyFailure?
    var playback: SpotifyPlayback?
    var whileAnswering: () -> Void = {}
    private(set) var asked = 0

    func restart() async throws { try run(.restart) }
    func togglePlayPause() async throws { try run(.playPause) }

    func playback() async throws -> SpotifyPlayback? {
        asked += 1
        whileAnswering()
        if let failure { throw failure }
        return playback
    }

    private func run(_ key: SpotifyKey) throws {
        commands.append(key)
        if let failure { throw failure }
    }
}

@MainActor
enum SpotifyFixtures {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let song = SpotifyPlayback(isPlaying: true, position: 83.42, song: .init(id: "track1", title: "A Song", artist: "The Band", length: 231.387))
    static let songJSON = #"{"is_playing":true,"progress_ms":83420,"timestamp":1800000000000,"device":{"name":"A Phone"},"item":{"id":"track1","name":"A Song","duration_ms":231387,"artists":[{"name":"The Band"}]}}"#

    static func tokens(access: String = "A1", refresh: String = "R1", expiresIn seconds: TimeInterval = 3600) -> SpotifyTokens {
        SpotifyTokens(access: access, refresh: refresh, expires: now.addingTimeInterval(seconds))
    }

    static func account(_ pocket: SpotifyPocket, _ wire: SpotifyWire) -> SpotifyAccount {
        SpotifyAccount(clientID: "client", store: pocket, send: wire.send, now: { now })
    }

    /// A connected remote no keyboard is wired to, whose clock reads `seconds` in turn.
    static func remote(player: SpotifyPlaying, clock seconds: [Double]) -> SpotifyRemote {
        var readings = seconds
        return SpotifyRemote(
            account: account(SpotifyPocket(tokens()), SpotifyWire()), player: player,
            settings: SettingsStore(defaults: UserDefaults(suiteName: "SpotifyFixtures-\(UUID().uuidString)")!),
            presses: Empty().eraseToAnyPublisher(), claim: { _ in }, clock: { readings.isEmpty ? 0 : readings.removeFirst() }
        )
    }

    static func grant(access: String, refresh: String? = nil) -> SpotifyWire.Answer {
        let extra = refresh.map { #","refresh_token":"\#($0)""# } ?? ""
        return .init(json: #"{"access_token":"\#(access)","token_type":"Bearer","scope":"x","expires_in":3600\#(extra)}"#)
    }
}
