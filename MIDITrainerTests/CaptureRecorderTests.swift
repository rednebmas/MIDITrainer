import XCTest
@testable import MIDITrainer

final class CaptureRecorderTests: XCTestCase {
    private var store: CaptureStore!
    private var recorder: CaptureRecorder!
    private var finished: [URL] = []

    override func setUpWithError() throws {
        store = try CaptureStore.temporary()
        recorder = CaptureRecorder(store: store, limits: .init(silence: 300, maxBytes: 4_000_000), context: ["device": "Test iPad", "appState": "foreground"])
        recorder.onFinished = { [unowned self] in finished.append($0) }
    }

    private func recordingFile() throws -> URL {
        try XCTUnwrap(try FileManager.default.contentsOfDirectory(at: store.recording, includingPropertiesForKeys: nil).first)
    }

    func testTheFirstNoteOpensASessionWhoseHeaderStartsItsClock() throws {
        recorder.midi(CaptureFixture.note(at: 0, host: 4_200))

        let records = try store.records(in: try recordingFile())
        XCTAssertEqual(records.map(\.marker), ["sessionStarted", nil])
        XCTAssertEqual(records[0].host, 4_200)
        XCTAssertEqual(records[0].wall, CaptureFixture.start)
        XCTAssertEqual(records[0].info?["format"], "1")
        XCTAssertEqual(records[0].info?["device"], "Test iPad")
        XCTAssertNotNil(records[0].info?["session"].flatMap(UUID.init(uuidString:)))
        XCTAssertEqual(records[1].bytes, "8080903c64")
        XCTAssertEqual(records[1].source, "MD-BT01")
        XCTAssertEqual(records[1].transport, .bluetooth)
    }

    func testNotesCloserThanTheSilenceLimitShareASession() throws {
        recorder.midi(CaptureFixture.note(at: 0))
        recorder.midi(CaptureFixture.note(at: 299))
        recorder.midi(CaptureFixture.note(at: 598))

        XCTAssertEqual(finished, [])
        XCTAssertEqual(try store.records(in: try recordingFile()).filter(\.isMIDI).count, 3)
    }

    func testANoteAfterALongSilenceStartsANewSession() throws {
        recorder.midi(CaptureFixture.note(at: 0))
        recorder.midi(CaptureFixture.note(at: 10))
        recorder.midi(CaptureFixture.note(at: 310))

        XCTAssertEqual(finished, store.pendingFiles())
        let first = try store.records(in: finished[0])
        XCTAssertEqual(first.filter(\.isMIDI).count, 2)
        XCTAssertEqual(first.last?.marker, "sessionEnded")
        XCTAssertEqual(first.last?.info, ["reason": "silence"])
        XCTAssertEqual(first.last?.wall, CaptureFixture.start.addingTimeInterval(310), "ended when the silence limit ran out")
        let second = try store.records(in: try recordingFile())
        XCTAssertEqual(second.first?.wall, CaptureFixture.start.addingTimeInterval(310))
        XCTAssertNotEqual(first[0].info?["session"], second[0].info?["session"])
    }

    func testTheSilenceCheckEndsAQuietSessionAndLeavesAnActiveOneOpen() throws {
        recorder.midi(CaptureFixture.note(at: 0))
        recorder.endIfSilent(at: CaptureFixture.start.addingTimeInterval(299))
        XCTAssertTrue(recorder.isOpen)

        recorder.endIfSilent(at: CaptureFixture.start.addingTimeInterval(300))
        XCTAssertFalse(recorder.isOpen)
        XCTAssertEqual(finished.count, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.recording.path), [])
    }

    func testStoppingEndsTheOpenSessionAndQueuesIt() throws {
        recorder.finish(reason: "stopped", at: CaptureFixture.start)
        XCTAssertEqual(finished, [], "nothing open, nothing to end")

        recorder.midi(CaptureFixture.note(at: 0))
        recorder.finish(reason: "stopped", at: CaptureFixture.start.addingTimeInterval(4))
        XCTAssertFalse(recorder.isOpen)
        XCTAssertEqual(finished, store.pendingFiles())
        XCTAssertEqual(try store.records(in: finished[0]).last?.info, ["reason": "stopped"])
    }

    func testAStoppedJournalTakesNothingMore() throws {
        let journal = CaptureJournal(store: store, context: [:]) { _ in }
        journal.midi(CaptureFixture.note(at: 0))
        journal.finish(reason: "stopped")
        journal.midi(CaptureFixture.note(at: 1))
        journal.finish(reason: "stopped")

        XCTAssertEqual(store.pendingFiles().count, 1)
        XCTAssertEqual(try store.records(in: store.pendingFiles()[0]).filter(\.isMIDI).count, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.recording.path), [])
    }

    func testMarkersAreKeptInsideASessionAndDroppedBetweenSessions() throws {
        recorder.marker("enteredBackground")
        XCTAssertFalse(recorder.isOpen, "a marker alone never opens a session")

        recorder.midi(CaptureFixture.note(at: 0))
        recorder.marker("bluetoothLinkDisconnected", info: ["name": "MD-BT01"], at: CaptureFixture.start.addingTimeInterval(5))
        let records = try store.records(in: try recordingFile())
        XCTAssertEqual(records.map(\.marker), ["sessionStarted", nil, "bluetoothLinkDisconnected"])
        XCTAssertEqual(records[2].info, ["name": "MD-BT01"])
    }

    func testAFullFileIsFinishedAndTheNextNoteContinuesInANewOne() throws {
        recorder = CaptureRecorder(store: store, limits: .init(silence: 300, maxBytes: 400))
        recorder.onFinished = { [unowned self] in finished.append($0) }
        for second in 0..<6 { recorder.midi(CaptureFixture.note(at: TimeInterval(second))) }

        XCTAssertFalse(finished.isEmpty)
        for file in finished { XCTAssertEqual(try store.records(in: file).last?.info, ["reason": "full"]) }
        let all = try (finished + [try recordingFile()]).flatMap { try store.records(in: $0) }
        XCTAssertEqual(all.filter(\.isMIDI).count, 6, "no note is lost across the split")
    }

    func testTheNextSessionHeaderCarriesWhatChangedSinceTheLast() throws {
        recorder.midi(CaptureFixture.note(at: 0))
        recorder.context["appState"] = "background"
        recorder.midi(CaptureFixture.note(at: 400))

        XCTAssertEqual(try store.records(in: finished[0])[0].info?["appState"], "foreground")
        XCTAssertEqual(try store.records(in: try recordingFile())[0].info?["appState"], "background")
    }
}
