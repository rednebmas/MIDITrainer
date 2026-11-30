import XCTest
@testable import MIDITrainer

private final class FakeRecordingServer: RecordingRemote, @unchecked Sendable {
    enum Reply {
        case stores
        case storesAs(String)
        case fails(Error)
    }

    var replies: [Reply] = []
    private(set) var received: [RecordingUpload] = []

    func upload(_ recording: RecordingUpload) async throws -> String {
        received.append(recording)
        switch replies.isEmpty ? .stores : replies.removeFirst() {
        case .stores: return recording.sessionId
        case .storesAs(let other): return other
        case .fails(let error): throw error
        }
    }
}

@MainActor
final class CaptureUploaderTests: XCTestCase {
    private var store: CaptureStore!
    private var server: FakeRecordingServer!
    private var uploader: CaptureUploader!

    override func setUp() async throws {
        store = try CaptureStore.temporary()
        server = FakeRecordingServer()
        uploader = CaptureUploader(store: store, remote: server)
    }

    func testFinishedSessionsAreSentOldestFirstAndRemovedOnceTheServerHasThem() async throws {
        let later = CaptureFixture.finishedSession(in: store, notes: 2, startingAt: 5_000)
        let earlier = CaptureFixture.finishedSession(in: store, notes: 4, startingAt: 0)
        let expected = try [earlier, later].map { try XCTUnwrap(RecordingUpload(sessionFile: Data(contentsOf: $0))) }

        let outcome = await uploader.uploadPending()

        XCTAssertEqual(outcome, .allUploaded)
        XCTAssertEqual(server.received, expected)
        XCTAssertEqual(store.pendingFiles(), [])
    }

    func testASessionStaysOnTheDeviceWhenTheServerCannotBeReached() async {
        let files = [0, 5_000].map { CaptureFixture.finishedSession(in: store, startingAt: $0) }
        server.replies = [.fails(URLError(.notConnectedToInternet))]

        let outcome = await uploader.uploadPending()

        XCTAssertEqual(outcome, .waiting)
        XCTAssertEqual(server.received.count, 1, "the pass stops at the first failure")
        XCTAssertEqual(store.pendingFiles(), files)
    }

    func testEverythingWaitsWhileSignedOutAndGoesOnceSignedIn() async {
        CaptureFixture.finishedSession(in: store)
        server.replies = [.fails(CardsAPIClient.Failure.unauthorized)]

        let signedOut = await uploader.uploadPending()
        XCTAssertEqual(signedOut, .waiting)
        XCTAssertEqual(store.pendingFiles().count, 1)

        let signedIn = await uploader.uploadPending()
        XCTAssertEqual(signedIn, .allUploaded)
        XCTAssertEqual(store.pendingFiles(), [])
    }

    func testASessionTheServerRefusesDoesNotHoldUpTheOnesBehindIt() async {
        let refused = CaptureFixture.finishedSession(in: store, startingAt: 0)
        CaptureFixture.finishedSession(in: store, startingAt: 5_000)
        server.replies = [.fails(CardsAPIClient.Failure.rejected(status: 400, message: nil))]

        let outcome = await uploader.uploadPending()

        XCTAssertEqual(outcome, .waiting)
        XCTAssertEqual(server.received.count, 2)
        XCTAssertEqual(store.pendingFiles(), [refused])
    }

    func testAFileIsKeptUnlessTheServerNamesThatSession() async {
        let file = CaptureFixture.finishedSession(in: store)
        server.replies = [.storesAs("some-other-session")]

        let outcome = await uploader.uploadPending()

        XCTAssertEqual(outcome, .waiting)
        XCTAssertEqual(store.pendingFiles(), [file])
    }

    func testAnUnreadableFileIsSkippedAndKept() async throws {
        let junk = store.pending.appending(path: "00-junk.jsonl")
        try Data("not a session".utf8).write(to: junk)
        CaptureFixture.finishedSession(in: store)

        let outcome = await uploader.uploadPending()

        XCTAssertEqual(outcome, .waiting)
        XCTAssertEqual(server.received.count, 1)
        XCTAssertEqual(store.pendingFiles(), [junk])
    }
}
