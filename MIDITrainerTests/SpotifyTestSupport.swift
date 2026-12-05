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

@MainActor
final class SpotifyPocket: SpotifyTokenKeeping {
    var tokens: SpotifyTokens?

    init(_ tokens: SpotifyTokens? = nil) {
        self.tokens = tokens
    }

    func load() -> SpotifyTokens? { tokens }
    func save(_ tokens: SpotifyTokens) { self.tokens = tokens }
    func clear() { tokens = nil }
}

@MainActor
enum SpotifyFixtures {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func tokens(access: String = "A1", refresh: String = "R1", expiresIn seconds: TimeInterval = 3600) -> SpotifyTokens {
        SpotifyTokens(access: access, refresh: refresh, expires: now.addingTimeInterval(seconds))
    }

    static func account(_ pocket: SpotifyPocket, _ wire: SpotifyWire) -> SpotifyAccount {
        SpotifyAccount(clientID: "client", store: pocket, send: wire.send, now: { now })
    }

    static func grant(access: String, refresh: String? = nil) -> SpotifyWire.Answer {
        let extra = refresh.map { #","refresh_token":"\#($0)""# } ?? ""
        return .init(json: #"{"access_token":"\#(access)","token_type":"Bearer","scope":"x","expires_in":3600\#(extra)}"#)
    }
}
