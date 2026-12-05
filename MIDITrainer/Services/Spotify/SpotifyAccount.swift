import Combine
import Foundation

/// His Spotify login on this device: signing in, and a token that is good whenever a key needs one.
final class SpotifyAccount: ObservableObject {
    private static let tokenPage = URL(string: "https://accounts.spotify.com/api/token")!
    private static let revoked = "invalid_grant"

    @Published private(set) var isConnected: Bool

    private let clientID: String
    private let store: SpotifyTokenKeeping
    private let send: SpotifyTransport
    private let now: () -> Date
    private var tokens: SpotifyTokens? {
        didSet { isConnected = tokens != nil }
    }
    private var refreshing: Task<SpotifyTokens, Error>?

    init(clientID: String, store: SpotifyTokenKeeping, send: @escaping SpotifyTransport = SpotifyHTTP.live, now: @escaping () -> Date = Date.init) {
        self.clientID = clientID
        self.store = store
        self.send = send
        self.now = now
        let kept = store.load()
        tokens = kept
        isConnected = kept != nil
    }

    /// Shows him Spotify's sign-in page through `browser`, which answers with the link Spotify sent him back on.
    func signIn(_ login: SpotifyLogin = SpotifyLogin(), through browser: (URL) async throws -> URL) async throws {
        let code = try login.code(from: await browser(login.authorizeURL(clientID: clientID)))
        keep(try await grant([
            "grant_type": "authorization_code", "code": code, "redirect_uri": SpotifyLogin.redirectURI,
            "client_id": clientID, "code_verifier": login.verifier,
        ]))
    }

    func disconnect() {
        refreshing?.cancel()
        refreshing = nil
        tokens = nil
        store.clear()
    }

    /// `refreshing` asks Spotify for a new token even when the one kept looks good, for when Spotify turned it down.
    func accessToken(refreshing force: Bool = false) async throws -> String {
        guard let tokens else { throw SpotifyFailure.signedOut }
        if tokens.isGood(at: now()), !force { return tokens.access }
        return try await refreshed(tokens).access
    }

    /// Keys pressed together share one refresh: Spotify may answer a refresh with a new refresh token, and the
    /// second of two refreshes would then be sent with one that no longer works.
    private func refreshed(_ old: SpotifyTokens) async throws -> SpotifyTokens {
        let refresh = refreshing ?? Task { try await self.refresh(old) }
        refreshing = refresh
        defer { refreshing = nil }
        return try await refresh.value
    }

    private func refresh(_ old: SpotifyTokens) async throws -> SpotifyTokens {
        do {
            let fresh = try await grant(["grant_type": "refresh_token", "refresh_token": old.refresh, "client_id": clientID], after: old)
            keep(fresh)
            return fresh
        } catch SpotifyFailure.signedOut {
            disconnect()
            throw SpotifyFailure.signedOut
        }
    }

    private func grant(_ fields: KeyValuePairs<String, String>, after old: SpotifyTokens? = nil) async throws -> SpotifyTokens {
        struct Refusal: Decodable { let error: String }
        let (data, response) = try await send(SpotifyHTTP.form(fields, to: Self.tokenPage))
        guard response.statusCode == 200 else {
            let isRevoked = (try? JSONDecoder().decode(Refusal.self, from: data))?.error == Self.revoked
            throw isRevoked ? SpotifyFailure.signedOut : SpotifyHTTP.rejection(data, response)
        }
        guard let tokens = try JSONDecoder().decode(SpotifyGrant.self, from: data).tokens(at: now(), after: old) else {
            throw SpotifyFailure.rejected(status: response.statusCode, message: nil)
        }
        return tokens
    }

    private func keep(_ fresh: SpotifyTokens) {
        tokens = fresh
        store.save(fresh)
    }
}
