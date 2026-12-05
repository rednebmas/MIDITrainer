import Foundation

/// What Spotify says is on: the song, how far into it, and whether it is going. A podcast or an advert is
/// playing with no song.
nonisolated struct SpotifyPlayback: Equatable, Sendable {
    struct Song: Equatable, Sendable {
        /// Spotify's own ID for the track. A file of his own has none.
        let id: String?
        let title: String
        let artist: String
        let length: Double
    }

    let isPlaying: Bool
    let position: Double?
    let song: Song?
}

extension SpotifyPlayback: Decodable {
    private enum Field: String, CodingKey {
        case isPlaying = "is_playing", position = "progress_ms", song = "item"
    }

    init(from decoder: Decoder) throws {
        let answer = try decoder.container(keyedBy: Field.self)
        isPlaying = try answer.decode(Bool.self, forKey: .isPlaying)
        position = try answer.decodeIfPresent(Double.self, forKey: .position).map { $0 / 1000 }
        song = try? answer.decodeIfPresent(Song.self, forKey: .song)
    }
}

extension SpotifyPlayback.Song: Decodable {
    private struct Artist: Decodable {
        let name: String
    }

    private enum Field: String, CodingKey {
        case id, title = "name", artists, length = "duration_ms"
    }

    init(from decoder: Decoder) throws {
        let item = try decoder.container(keyedBy: Field.self)
        id = try item.decodeIfPresent(String.self, forKey: .id)
        title = try item.decode(String.self, forKey: .title)
        artist = try item.decode([Artist].self, forKey: .artists).map(\.name).joined(separator: ", ")
        length = try item.decode(Double.self, forKey: .length) / 1000
    }
}
