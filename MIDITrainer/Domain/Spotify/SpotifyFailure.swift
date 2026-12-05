import Foundation

nonisolated enum SpotifyFailure: Error, Equatable {
    /// No login is kept, or Spotify no longer accepts the one that is.
    case signedOut
    case nothingPlaying
    /// The sign-in page did not hand over a code. The reason is Spotify's own word for it.
    case refused(String)
    case rejected(status: Int, message: String?)

    var message: String {
        switch self {
        case .signedOut: "Connect Spotify again."
        case .nothingPlaying: "Nothing is playing on Spotify."
        case .refused(let reason): "Spotify did not sign you in (\(reason))."
        case .rejected(_, let message?): "Spotify: \(message)"
        case .rejected(let status, nil): "Spotify answered \(status)."
        }
    }
}
