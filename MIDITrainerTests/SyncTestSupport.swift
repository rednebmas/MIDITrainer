import XCTest
@testable import MIDITrainer

/// One device's database, with helpers to write practice rows and read them back.
struct SyncTestDevice {
    let db: Database
    let sync: SyncRepository
    let mistakes: MistakeQueueRepository

    init() {
        db = try! Database(path: NSTemporaryDirectory() + "sync_\(UUID().uuidString).sqlite")
        sync = SyncRepository(db: db)
        mistakes = MistakeQueueRepository(db: db)
    }

    func execute(_ sql: String) throws {
        try db.readWrite { try Database.execute(statement: sql, db: $0) }
    }

    func query(_ sql: String) throws -> [[RowValue]] {
        try db.readWrite { try SQLStatement(sql, $0).rows() }
    }

    func count(_ table: String) throws -> Int {
        Int(try query("SELECT COUNT(*) FROM \(table);")[0][0].integer ?? -1)
    }

    /// A session with one sequence, one note and one attempt, each pointing at its parent.
    func answerQuestion(at time: Double = 1_700_000_000) throws {
        try execute("""
        INSERT INTO settings_snapshot (keyRoot, scaleType, excludedDegrees, allowedOctaves, melodyLength, bpm, createdAt)
        VALUES (0, 'major', '', '4', 4, 80, \(time));
        INSERT INTO practice_session (settingsSnapshotId, startedAt) VALUES (last_insert_rowid(), \(time));
        INSERT INTO melody_sequence (sessionId, settingsSnapshotId, seed, createdAt)
        VALUES (last_insert_rowid(), (SELECT MAX(id) FROM settings_snapshot), -42, \(time));
        INSERT INTO melody_note (sequenceId, noteIndex, startBeat, durationBeats, midiNoteNumber)
        VALUES (last_insert_rowid(), 0, 0, 1, 60);
        INSERT INTO note_attempt (sessionId, sequenceId, melodyNoteId, noteIndexInMelody, expectedMidiNoteNumber,
            guessedMidiNoteNumber, isCorrect, timestamp, keyRoot, scaleType)
        VALUES ((SELECT MAX(id) FROM practice_session), (SELECT MAX(id) FROM melody_sequence), last_insert_rowid(),
            0, 60, 60, 1, \(time), 0, 'major');
        """)
    }

    /// Attempts whose session, sequence and note all resolve to rows on this device.
    func linkedAttemptCount() throws -> Int {
        Int(try query("""
        SELECT COUNT(*) FROM note_attempt a
        JOIN practice_session s ON s.id = a.sessionId
        JOIN melody_sequence q ON q.id = a.sequenceId AND q.sessionId = s.id
        JOIN melody_note n ON n.id = a.melodyNoteId AND n.sequenceId = q.id;
        """)[0][0].integer ?? -1)
    }

    /// Uploads everything pending and applies it to `other`, through the wire encoding.
    func send(to other: SyncTestDevice, limit: Int = 10_000) throws {
        while let outgoing = try sync.nextOutgoingBatch(limit: limit) {
            let cursor = try other.sync.state().cursor
            try other.sync.apply(try SyncBatch(encoded: outgoing.batch.encoded()), seq: cursor + 1)
            try sync.markPushed(outgoing, seq: cursor + 1)
        }
    }

    /// Two devices sharing one history: `first` seeded it and the returned device joined.
    static func pair() throws -> (first: SyncTestDevice, second: SyncTestDevice) {
        let first = SyncTestDevice()
        let second = SyncTestDevice()
        try first.sync.enroll(generation: 1, device: 1, replacingLocalHistory: false)
        try second.sync.enroll(generation: 1, device: 2, replacingLocalHistory: true)
        return (first, second)
    }
}
