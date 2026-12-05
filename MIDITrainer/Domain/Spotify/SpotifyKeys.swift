import Foundation

/// What a key of his keyboard does to the song playing on Spotify.
nonisolated enum SpotifyKey: String, Equatable, Sendable {
    case restart, playPause
}

/// The keys of his keyboard that run Spotify, on whichever device is playing. They work in every part of the
/// app, so while Spotify is connected they are never notes.
nonisolated struct SpotifyKeys: Codable, Equatable, Sendable, KeyJobs {
    var restartKey: Int? { didSet { release(restartKey, from: \.restartKey) } }
    var playPauseKey: Int? { didSet { release(playPauseKey, from: \.playPauseKey) } }

    static let keyJobs: [(WritableKeyPath<SpotifyKeys, Int?>, SpotifyKey)] = [
        (\.restartKey, .restart), (\.playPauseKey, .playPause),
    ]
}
