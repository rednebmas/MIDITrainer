import CryptoKit
import Foundation

/// One try at signing in to Spotify, by authorization code with PKCE: the app holds no secret, so it proves the
/// code is its own with a verifier only it has seen.
nonisolated struct SpotifyLogin: Equatable, Sendable {
    static let callbackScheme = "miditrainer"
    static let redirectURI = "\(callbackScheme)://spotify-login"
    /// Run the playback, and read whether it is playing so one key can both pause and resume.
    static let scopes = "user-modify-playback-state user-read-playback-state"
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    let verifier: String
    let state: String

    init(verifier: String = SpotifyLogin.random(64), state: String = SpotifyLogin.random(16)) {
        self.verifier = verifier
        self.state = state
    }

    var challenge: String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    func authorizeURL(clientID: String) -> URL {
        var page = URLComponents(string: "https://accounts.spotify.com/authorize")!
        page.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "scope", value: Self.scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
        ]
        return page.url!
    }

    /// The code in the link Spotify sends him back with, when the link answers this login.
    func code(from answer: URL) throws -> String {
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }
        if let error = value("error") { throw SpotifyFailure.refused(error) }
        guard value("state") == state else { throw SpotifyFailure.refused("state") }
        guard let code = value("code") else { throw SpotifyFailure.refused("code") }
        return code
    }

    static func random(_ length: Int) -> String {
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in alphabet.randomElement(using: &generator)! })
    }
}
