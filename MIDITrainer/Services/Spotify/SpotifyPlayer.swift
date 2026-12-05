import Foundation

protocol SpotifyPlaying {
    func restart() async throws
    func togglePlayPause() async throws
    /// What is on, or nil with nothing on Spotify.
    func playback() async throws -> SpotifyPlayback?
}

/// Runs the song playing on his Spotify account through Spotify's Web API. A command goes to whichever device
/// is playing, so the iPad can send the song on his iPhone back to its start.
struct SpotifyPlayer: SpotifyPlaying {
    private static let player = URL(string: "https://api.spotify.com/v1/me/player")!
    private static let unauthorized = 401
    private static let nothing = 204

    let account: SpotifyAccount
    var send: SpotifyTransport = SpotifyHTTP.live

    func restart() async throws {
        _ = try await ask("PUT", Self.player.appending(path: "seek").appending(queryItems: [URLQueryItem(name: "position_ms", value: "0")]))
    }

    func togglePlayPause() async throws {
        guard let playback = try await playback() else { throw SpotifyFailure.nothingPlaying }
        _ = try await ask("PUT", Self.player.appending(path: playback.isPlaying ? "pause" : "play"))
    }

    func playback() async throws -> SpotifyPlayback? {
        let (data, response) = try await ask("GET", Self.player)
        return response.statusCode == Self.nothing ? nil : try JSONDecoder().decode(SpotifyPlayback.self, from: data)
    }

    /// A token Spotify turns down is refreshed once, and the request sent again.
    private func ask(_ method: String, _ url: URL) async throws -> (Data, HTTPURLResponse) {
        let first = try await answer(method, url, token: account.accessToken())
        guard first.1.statusCode == Self.unauthorized else { return try accepted(first) }
        return try accepted(await answer(method, url, token: account.accessToken(refreshing: true)))
    }

    private func answer(_ method: String, _ url: URL, token: String) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = method == "GET" ? nil : Data()
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await send(request)
    }

    private func accepted(_ answer: (Data, HTTPURLResponse)) throws -> (Data, HTTPURLResponse) {
        guard (200..<300).contains(answer.1.statusCode) else { throw SpotifyHTTP.rejection(answer.0, answer.1) }
        return answer
    }
}
