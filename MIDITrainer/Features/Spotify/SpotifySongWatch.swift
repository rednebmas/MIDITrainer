import Combine
import Foundation

/// What is on Spotify while he plays, for the recording: the piano coach reads which song he played along to
/// and where in it each bar fell. Spotify has no way to tell an app that the song changed, so it is asked, and
/// only by a key he plays: with nobody at the keyboard nothing is asked.
final class SpotifySongWatch: ObservableObject {
    /// One answer from Spotify, and how long it took. The position is the song's at some moment in that time.
    struct Reading: Equatable {
        let playback: SpotifyPlayback?
        let seconds: Double

        /// The reading as a recording's `spotifySong` marker says it, written when Spotify has answered.
        var captureInfo: [String: String] {
            var info = ["playing": String(playback?.isPlaying ?? false), "seconds": Self.hundredths(seconds)]
            info["position"] = playback?.position.map(Self.hundredths)
            info["title"] = playback?.song?.title
            info["artist"] = playback?.song?.artist
            info["id"] = playback?.song?.id
            info["length"] = (playback?.song?.length).map(Self.hundredths)
            return info
        }

        private static func hundredths(_ seconds: Double) -> String {
            String(format: "%.2f", seconds)
        }
    }

    static let gap = 15.0

    @Published private(set) var last: Reading?

    private let player: SpotifyPlaying
    private let isConnected: () -> Bool
    private let clock: () -> Double
    private var asked: Double?

    init(player: SpotifyPlaying, isConnected: @escaping () -> Bool, clock: @escaping () -> Double) {
        self.player = player
        self.isConnected = isConnected
        self.clock = clock
    }

    /// Asks Spotify what is on when the last asking is `gap` old. An asking Spotify turns down leaves no
    /// reading, and the next waits its turn like any other.
    func keyboardPlayed() async {
        let start = clock()
        guard isConnected(), asked.map({ start - $0 >= Self.gap }) ?? true else { return }
        asked = start
        do {
            last = Reading(playback: try await player.playback(), seconds: clock() - start)
        } catch {
            return
        }
    }

    /// A Spotify key has just moved or stopped the song, so the last reading no longer says where it is.
    func askAtNextKey() {
        asked = nil
    }
}
