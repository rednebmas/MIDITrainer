import Foundation

/// His Spotify login as the app keeps it: a token that runs the playback for an hour, and one that buys the next.
nonisolated struct SpotifyTokens: Codable, Equatable, Sendable {
    private static let margin: TimeInterval = 60

    var access: String
    var refresh: String
    var expires: Date

    func isGood(at now: Date) -> Bool {
        expires.timeIntervalSince(now) > Self.margin
    }
}

/// What Spotify's token page answers. A refresh may come back with no new refresh token; the old one stands.
nonisolated struct SpotifyGrant: Decodable {
    let access_token: String
    let expires_in: TimeInterval
    let refresh_token: String?

    func tokens(at now: Date, after old: SpotifyTokens?) -> SpotifyTokens? {
        guard let refresh = refresh_token ?? old?.refresh else { return nil }
        return SpotifyTokens(access: access_token, refresh: refresh, expires: now.addingTimeInterval(expires_in))
    }
}
