import XCTest
@testable import MIDITrainer

final class RecordingUploadTests: XCTestCase {
    func testAnUploadIsReadEntirelyFromTheSessionFile() throws {
        let store = try CaptureStore.temporary()
        let file = try Data(contentsOf: CaptureFixture.finishedSession(in: store, notes: 3))
        let header = try XCTUnwrap(CaptureCoding.records(in: file).first)

        let upload = try XCTUnwrap(RecordingUpload(sessionFile: file))
        XCTAssertEqual(upload.sessionId, header.info?["session"])
        XCTAssertEqual(upload.deviceName, "Test iPad")
        XCTAssertEqual(upload.startedAt, "2027-01-15T08:00:00.000Z")
        XCTAssertEqual(upload.endedAt, "2027-01-15T08:00:02.000Z", "the last note, not the silence that closed the session")
        XCTAssertEqual(upload.eventCount, 3)
    }

    func testTimesAreSentExactlyAsTheFileHasThem() throws {
        let store = try CaptureStore.temporary()
        let file = try Data(contentsOf: CaptureFixture.finishedSession(in: store, notes: 2, startingAt: 47.002))

        let upload = try XCTUnwrap(RecordingUpload(sessionFile: file))
        XCTAssertEqual(upload.startedAt, "2027-01-15T08:00:47.002Z")
        XCTAssertEqual(upload.endedAt, "2027-01-15T08:00:48.002Z")
        XCTAssertTrue(String(decoding: file, as: UTF8.self).contains(#""wall":"2027-01-15T08:00:47.002Z""#))
    }

    func testTheLogIsTheWholeFileAsRawDeflate() throws {
        let store = try CaptureStore.temporary()
        let file = try Data(contentsOf: CaptureFixture.finishedSession(in: store))

        let upload = try XCTUnwrap(RecordingUpload(sessionFile: file))
        let packed = try XCTUnwrap(Data(base64Encoded: upload.log))
        XCTAssertEqual(try (packed as NSData).decompressed(using: .zlib) as Data, file)
    }

    func testAFileCutOffMidLineStillUploadsItsWholeLines() throws {
        let store = try CaptureStore.temporary()
        let file = try Data(contentsOf: CaptureFixture.finishedSession(in: store, notes: 2)) + Data(#"{"bytes":"8080"#.utf8)

        XCTAssertEqual(RecordingUpload(sessionFile: file)?.eventCount, 2)
    }

    func testAFileWithNoSessionHeaderCannotBeUploaded() throws {
        let line = try CaptureCoding.line(for: CaptureFixture.note(at: 0))
        XCTAssertNil(RecordingUpload(sessionFile: line))
        XCTAssertNil(RecordingUpload(sessionFile: Data()))
    }
}

final class CaptureStoreTests: XCTestCase {
    func testASessionLeftBehindByADeadProcessIsQueuedForUpload() throws {
        let store = try CaptureStore.temporary()
        let recorder = CaptureRecorder(store: store)
        recorder.midi(CaptureFixture.note(at: 0))
        XCTAssertEqual(store.pendingFiles(), [])

        store.adoptOrphans()
        XCTAssertEqual(store.pendingFiles().count, 1)
        XCTAssertEqual(try store.records(in: store.pendingFiles()[0]).filter(\.isMIDI).count, 1)
    }

    func testRemovingAllLeavesNothingWrittenOrWaiting() throws {
        let store = try CaptureStore.temporary()
        CaptureFixture.finishedSession(in: store)
        CaptureRecorder(store: store).midi(CaptureFixture.note(at: 0))

        store.removeAll()
        XCTAssertEqual(store.pendingFiles(), [])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.recording.path), [])
    }

    func testPendingSessionsAreListedOldestFirst() throws {
        let store = try CaptureStore.temporary()
        let later = CaptureFixture.finishedSession(in: store, startingAt: 5_000)
        let earlier = CaptureFixture.finishedSession(in: store, startingAt: 0)

        XCTAssertEqual(store.pendingFiles(), [earlier, later])
    }

    func testPruningDropsTheOldestSessionsUntilTheRestFit() throws {
        let store = try CaptureStore.temporary()
        let files = [0, 5_000, 10_000].map { CaptureFixture.finishedSession(in: store, startingAt: $0) }
        let size = try Data(contentsOf: files[2]).count

        store.prune(keeping: size * 2 + 10)
        XCTAssertEqual(store.pendingFiles(), Array(files.dropFirst()))

        store.prune(keeping: size * 2 + 10)
        XCTAssertEqual(store.pendingFiles().count, 2, "nothing more goes once it fits")
    }
}
