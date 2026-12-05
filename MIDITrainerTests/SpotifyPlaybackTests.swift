import XCTest
@testable import MIDITrainer

@MainActor
final class SpotifyPlaybackTests: XCTestCase {
    private func playback(_ json: String) throws -> SpotifyPlayback {
        try JSONDecoder().decode(SpotifyPlayback.self, from: Data(json.utf8))
    }

    func testTheSongAndHowFarIntoItAreReadFromSpotifysAnswer() throws {
        XCTAssertEqual(try playback(SpotifyFixtures.songJSON), SpotifyFixtures.song)
    }

    func testEveryArtistOfTheSongIsNamed() throws {
        let json = SpotifyFixtures.songJSON.replacingOccurrences(of: #"[{"name":"The Band"}]"#, with: #"[{"name":"The Band"},{"name":"A Guest"}]"#)
        XCTAssertEqual(try playback(json).song?.artist, "The Band, A Guest")
    }

    func testAPodcastOrAnAdvertIsPlayingWithNoSong() throws {
        XCTAssertEqual(try playback(#"{"is_playing":true,"progress_ms":1500,"item":null}"#), SpotifyPlayback(isPlaying: true, position: 1.5, song: nil))
        let episode = #"{"is_playing":false,"progress_ms":null,"item":{"id":"e1","name":"An Episode","duration_ms":1000,"show":{"name":"A Show"}}}"#
        XCTAssertEqual(try playback(episode), SpotifyPlayback(isPlaying: false, position: nil, song: nil))
    }

    func testAFileOfHisOwnHasNoSpotifyID() throws {
        let json = SpotifyFixtures.songJSON.replacingOccurrences(of: #""id":"track1""#, with: #""id":null"#)
        XCTAssertNil(try playback(json).song?.id)
    }

    func testWhatTheRecordingIsToldOfASong() {
        XCTAssertEqual(SpotifySongWatch.Reading(playback: SpotifyFixtures.song, seconds: 0.204).captureInfo, [
            "playing": "true", "position": "83.42", "title": "A Song", "artist": "The Band", "id": "track1", "length": "231.39", "seconds": "0.20",
        ])
    }

    func testWhatTheRecordingIsToldWithNothingOnSpotify() {
        XCTAssertEqual(SpotifySongWatch.Reading(playback: nil, seconds: 0.1).captureInfo, ["playing": "false", "seconds": "0.10"])
        let advert = SpotifyPlayback(isPlaying: true, position: 1.5, song: nil)
        XCTAssertEqual(SpotifySongWatch.Reading(playback: advert, seconds: 0.1).captureInfo, ["playing": "true", "position": "1.50", "seconds": "0.10"])
    }
}
