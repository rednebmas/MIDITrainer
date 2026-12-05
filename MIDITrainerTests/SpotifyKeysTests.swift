import XCTest
@testable import MIDITrainer

@MainActor
final class SpotifyKeysTests: XCTestCase {
    private var defaults: UserDefaults!
    private var settings: SettingsStore!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "SpotifyKeysTests-\(UUID().uuidString)")!
        settings = SettingsStore(defaults: defaults)
    }

    func testOneKeyDoesOneSpotifyJob() {
        var keys = SpotifyKeys()
        XCTAssertNil(keys.action(ofKey: 21), "no key runs Spotify until he picks one")
        keys.restartKey = 21
        XCTAssertEqual(keys.action(ofKey: 21), .restart)
        keys.playPauseKey = 21
        XCTAssertNil(keys.restartKey)
        XCTAssertEqual(keys.action(ofKey: 21), .playPause)
        XCTAssertEqual(keys.keys, [21])
    }

    func testASpotifyKeyIsTakenFromTheLessonKeyThatHadIt() {
        settings.lessons.playKey = 21
        settings.lessons.fasterKey = 22
        settings.spotify.restartKey = 21
        XCTAssertNil(settings.lessons.playKey)
        XCTAssertEqual(settings.lessons.fasterKey, 22)
        XCTAssertEqual(settings.spotify.restartKey, 21)
    }

    func testALessonKeyIsTakenFromTheSpotifyKeyThatHadIt() {
        settings.spotify.restartKey = 21
        settings.spotify.playPauseKey = 22
        settings.lessons.fasterKey = 22
        XCTAssertNil(settings.spotify.playPauseKey)
        XCTAssertEqual(settings.spotify.restartKey, 21)
        XCTAssertEqual(settings.lessons.fasterKey, 22)
    }

    func testASpotifyKeyIsNeverAlsoAReplayHotkey() {
        settings.replayHotkeyNotes = [30, 31]
        settings.spotify.restartKey = 30
        XCTAssertEqual(settings.replayHotkeyNotes, [31])
        settings.replayHotkeyNotes.insert(30)
        XCTAssertNil(settings.spotify.restartKey)
        XCTAssertEqual(settings.replayHotkeyNotes, [30, 31])
    }

    func testTheKeysAreKeptOnTheDevice() {
        settings.spotify.restartKey = 21
        settings.spotify.playPauseKey = 23
        XCTAssertEqual(SettingsStore(defaults: defaults).spotify, settings.spotify)
    }
}
