import CoreMIDI
import XCTest
@testable import MIDITrainer

/// The whole capture path with a real CoreMIDI keyboard: only an account the server allows is ever recorded.
@MainActor
final class MIDICaptureAccountTests: XCTestCase {
    private var client = MIDIClientRef()
    private var keyboard = MIDIEndpointRef()
    private var store: CaptureStore!
    private var defaults: UserDefaults!
    private var account: FakePermissionServer!
    private var uploads: FakeRecordingServer!
    private var permission: CapturePermission!
    private var capture: MIDICapture?

    override func setUp() async throws {
        let status = MIDIClientCreate("MIDICaptureAccountTests" as CFString, nil, nil, &client)
        try XCTSkipUnless(status == noErr, "The Simulator's MIDI server can't be reached (\(status))")
        XCTAssertEqual(MIDISourceCreate(client, "Account Test Keyboard" as CFString, &keyboard), noErr)
        store = try CaptureStore.temporary()
        defaults = try XCTUnwrap(UserDefaults(suiteName: "capture-account-\(UUID().uuidString)"))
        uploads = FakeRecordingServer()
    }

    override func tearDown() async throws {
        capture = nil
        MIDIClientDispose(client)
    }

    /// Starts the app's capture as a launch would, with the server giving `reply` to "may this account record?".
    private func launch(serverSays reply: FakePermissionServer.Reply) async {
        account = FakePermissionServer(reply)
        permission = CapturePermission(remote: account, defaults: defaults)
        let adapter = CoreMIDIAdapter()
        capture = MIDICapture(keyboard: adapter, bluetooth: BluetoothMIDIConnector(), settings: SettingsStore(defaults: defaults),
                              cards: CardsModel(midiService: adapter), store: store, permission: permission, server: uploads)
        await permission.refresh()
    }

    private func serverNowSays(_ reply: FakePermissionServer.Reply) async {
        account.reply = reply
        await permission.refresh()
    }

    private func playThreeNotes() async throws {
        for note: UInt8 in [60, 64, 67] {
            var packets = MIDIPacketList()
            let packet = MIDIPacketListInit(&packets)
            MIDIPacketListAdd(&packets, 1024, packet, mach_absolute_time(), 3, [0x90, note, 90])
            XCTAssertEqual(MIDIReceived(keyboard, &packets), noErr)
        }
        try await Task.sleep(for: .milliseconds(400))
    }

    private func filesBeingWritten() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: store.recording, includingPropertiesForKeys: nil)
    }

    func testAnAccountThatMayNotRecordLeavesNoTrace() async throws {
        await launch(serverSays: .mayRecord(false))
        try await playThreeNotes()

        XCTAssertEqual(try filesBeingWritten(), [])
        XCTAssertEqual(store.pendingFiles(), [])
        XCTAssertEqual(uploads.received, [])
    }

    func testASignedOutAppRecordsNothing() async throws {
        await launch(serverSays: .fails(CardsAPIClient.Failure.unauthorized))
        try await playThreeNotes()

        XCTAssertEqual(try filesBeingWritten(), [])
        XCTAssertEqual(store.pendingFiles(), [])
    }

    func testNothingIsRecordedBeforeTheServerHasAnswered() async throws {
        await launch(serverSays: .fails(URLError(.notConnectedToInternet)))
        try await playThreeNotes()

        XCTAssertEqual(try filesBeingWritten(), [])
    }

    func testAnAllowedAccountIsRecordedFromEverySource() async throws {
        await launch(serverSays: .mayRecord(true))
        try await playThreeNotes()

        let file = try XCTUnwrap(try filesBeingWritten().first)
        let notes = try store.records(in: file).filter(\.isMIDI)
        XCTAssertEqual(notes.map(\.bytes), ["903c5a", "90405a", "90435a"])
        XCTAssertEqual(Set(notes.map(\.source)), ["Account Test Keyboard"])
    }

    func testAPressOfASpotifyKeyIsWrittenBesideTheNotesWithWhatCameOfIt() async throws {
        await launch(serverSays: .mayRecord(true))
        let player = FakeSpotifyPlayer()
        let remote = SpotifyFixtures.remote(player: player, clock: [0, 0.25, 1, 1.5])
        capture?.mark(pressesOf: remote)
        try await playThreeNotes()

        await remote.press(.restart)
        player.failure = .nothingPlaying
        await remote.press(.playPause)
        try await Task.sleep(for: .milliseconds(200))

        let file = try XCTUnwrap(try filesBeingWritten().first)
        let presses = try store.records(in: file).filter { $0.marker == "spotifyKey" }
        XCTAssertEqual(presses.map(\.info), [
            ["key": "restart", "seconds": "0.25"],
            ["key": "playPause", "seconds": "0.50", "problem": "Nothing is playing on Spotify."],
        ])
    }

    func testTheSongOnSpotifyIsWrittenBesideTheNotesHePlays() async throws {
        await launch(serverSays: .mayRecord(true))
        let player = FakeSpotifyPlayer()
        player.playback = SpotifyFixtures.song
        let remote = SpotifyFixtures.remote(player: player, clock: [])
        capture?.mark(songsOf: remote.songs)
        try await playThreeNotes()

        let file = try XCTUnwrap(try filesBeingWritten().first)
        let songs = try store.records(in: file).filter { $0.marker == "spotifySong" }
        XCTAssertEqual(songs.map(\.info), [[
            "playing": "true", "position": "83.42", "title": "A Song", "artist": "The Band", "id": "track1", "length": "231.39", "seconds": "0.00",
        ]], "three keys inside fifteen seconds are one asking")
    }

    func testSpotifyIsNotAskedWhatIsOnForAnAccountThatMayNotRecord() async throws {
        await launch(serverSays: .mayRecord(false))
        let player = FakeSpotifyPlayer()
        let remote = SpotifyFixtures.remote(player: player, clock: [])
        capture?.mark(songsOf: remote.songs)
        try await playThreeNotes()

        XCTAssertEqual(player.asked, 0)
    }

    func testLettingGoOfCaptureStopsItsRecording() async throws {
        await launch(serverSays: .mayRecord(true))
        weak var released = capture
        capture = nil
        XCTAssertNil(released)

        try await playThreeNotes()
        XCTAssertEqual(try filesBeingWritten(), [])
    }

    func testARememberedYesRecordsAtLaunchWithoutWaitingForTheServer() async throws {
        await launch(serverSays: .mayRecord(true))
        capture = nil

        await launch(serverSays: .fails(URLError(.notConnectedToInternet)))
        try await playThreeNotes()
        XCTAssertEqual(try filesBeingWritten().count, 1)
    }

    func testARecordingAlreadyOnTheDeviceIsRemovedNotSentForAnAccountThatMayNotRecord() async throws {
        CaptureFixture.finishedSession(in: store)
        await launch(serverSays: .mayRecord(false))

        XCTAssertEqual(store.pendingFiles(), [])
        XCTAssertEqual(uploads.received, [])
    }

    func testARefusalStopsRecordingAndRemovesWhatWasRecorded() async throws {
        await launch(serverSays: .mayRecord(true))
        try await playThreeNotes()
        XCTAssertEqual(try filesBeingWritten().count, 1)

        await serverNowSays(.mayRecord(false))
        try await playThreeNotes()

        XCTAssertEqual(try filesBeingWritten(), [])
        XCTAssertEqual(store.pendingFiles(), [])
    }

    func testSigningOutStopsRecordingAndKeepsWhatWasRecorded() async throws {
        await launch(serverSays: .mayRecord(true))
        try await playThreeNotes()

        await serverNowSays(.fails(CardsAPIClient.Failure.unauthorized))
        try await playThreeNotes()

        XCTAssertEqual(try filesBeingWritten(), [])
        let kept = try XCTUnwrap(store.pendingFiles().first)
        XCTAssertEqual(try store.records(in: kept).filter(\.isMIDI).count, 3, "the notes played while signed out are not in it")
        XCTAssertEqual(uploads.received, [], "and nothing is sent while signed out")
    }
}
