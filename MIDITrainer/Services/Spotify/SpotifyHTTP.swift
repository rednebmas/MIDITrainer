import Foundation

typealias SpotifyTransport = (URLRequest) async throws -> (Data, HTTPURLResponse)

enum SpotifyHTTP {
    static let live: SpotifyTransport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SpotifyFailure.rejected(status: 0, message: nil) }
        return (data, http)
    }

    static func form(_ fields: KeyValuePairs<String, String>, to url: URL) -> URLRequest {
        var body = URLComponents()
        body.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data((body.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        return request
    }

    /// Why Spotify turned a request down, in its own words when it gave any. The player answers
    /// `{"error": {"message": …}}` and the token page `{"error": …, "error_description": …}`.
    static func rejection(_ data: Data, _ response: HTTPURLResponse) -> SpotifyFailure {
        struct Player: Decodable {
            struct Problem: Decodable { let message: String }
            let error: Problem
        }
        struct Token: Decodable { let error_description: String }
        let message = (try? JSONDecoder().decode(Player.self, from: data))?.error.message
            ?? (try? JSONDecoder().decode(Token.self, from: data))?.error_description
        return .rejected(status: response.statusCode, message: message)
    }
}
