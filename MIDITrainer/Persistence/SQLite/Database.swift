import Foundation
import SQLite3

nonisolated let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

struct Migration {
    let version: Int
    let statements: [String]
}

nonisolated final class Database {
    private let db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.sambender.miditrainer.sqlite")
    private let migrations: [Migration]

    init(path: String = Database.defaultPath(), migrations: [Migration] = Database.defaultMigrations) throws {
        var handle: OpaquePointer?
        if sqlite3_open(path, &handle) != SQLITE_OK {
            throw DatabaseError.openFailed(message: String(cString: sqlite3_errmsg(handle)))
        }
        db = handle
        sqlite3_busy_timeout(handle, 5000)
        self.migrations = migrations
        try migrateIfNeeded()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    func readWrite<T>(_ block: (OpaquePointer) throws -> T) rethrows -> T {
        try queue.sync {
            guard let db else { throw DatabaseError.invalidHandle }
            return try block(db)
        }
    }

    private func migrateIfNeeded() throws {
        try readWrite { db in
            let currentVersion = try Database.userVersion(db: db)
            let sortedMigrations = migrations.sorted { $0.version < $1.version }
            for migration in sortedMigrations where migration.version > currentVersion {
                for statement in migration.statements {
                    try Database.execute(statement: statement, db: db)
                }
                try Database.execute(statement: "PRAGMA user_version = \(migration.version);", db: db)
            }
        }
    }
}

extension Database {
    static func defaultPath() -> String {
        let urls = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        let baseURL = urls.first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return baseURL.appendingPathComponent("miditrainer.sqlite").path
    }

    /// Where this device's history is copied before a sync replaces it with the account's.
    static var backupBeforeSyncURL: URL {
        URL(fileURLWithPath: defaultPath()).deletingLastPathComponent().appendingPathComponent("miditrainer-before-sync.sqlite")
    }

    static let defaultMigrations: [Migration] = {
        let initialClearance = QueuedMistake.initialClearanceDistance
        return [
            Migration(version: 1, statements: [
                """
                CREATE TABLE IF NOT EXISTS settings_snapshot (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    keyRoot INTEGER NOT NULL,
                    scaleType TEXT NOT NULL,
                    excludedDegrees TEXT NOT NULL,
                    allowedOctaves TEXT NOT NULL,
                    melodyLength INTEGER NOT NULL,
                    bpm INTEGER NOT NULL,
                    createdAt REAL NOT NULL
                );
                """,
                """
                CREATE TABLE IF NOT EXISTS practice_session (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    settingsSnapshotId INTEGER NOT NULL,
                    startedAt REAL NOT NULL
                );
                """,
                """
                CREATE TABLE IF NOT EXISTS melody_sequence (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    sessionId INTEGER NOT NULL,
                    settingsSnapshotId INTEGER NOT NULL,
                    seed INTEGER,
                    createdAt REAL NOT NULL
                );
                """,
                """
                CREATE TABLE IF NOT EXISTS melody_note (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    sequenceId INTEGER NOT NULL,
                    noteIndex INTEGER NOT NULL,
                    startBeat REAL NOT NULL,
                    durationBeats REAL NOT NULL,
                    midiNoteNumber INTEGER NOT NULL
                );
                """,
                """
                CREATE TABLE IF NOT EXISTS note_attempt (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    sessionId INTEGER NOT NULL,
                    sequenceId INTEGER NOT NULL,
                    melodyNoteId INTEGER,
                    noteIndexInMelody INTEGER NOT NULL,
                    expectedMidiNoteNumber INTEGER NOT NULL,
                    guessedMidiNoteNumber INTEGER NOT NULL,
                    expectedScaleDegree INTEGER,
                    guessedScaleDegree INTEGER,
                    expectedInterval INTEGER,
                    guessedInterval INTEGER,
                    isCorrect INTEGER NOT NULL,
                    timestamp REAL NOT NULL,
                    keyRoot INTEGER NOT NULL,
                    scaleType TEXT NOT NULL
                );
                """,
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_key ON note_attempt(keyRoot, scaleType);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_expectedScaleDegree ON note_attempt(expectedScaleDegree);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_guessedScaleDegree ON note_attempt(guessedScaleDegree);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_expectedInterval ON note_attempt(expectedInterval);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_guessedInterval ON note_attempt(guessedInterval);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_noteIndexInMelody ON note_attempt(noteIndexInMelody);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_sequenceId ON note_attempt(sequenceId);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_sessionId ON note_attempt(sessionId);",
                "CREATE INDEX IF NOT EXISTS idx_note_attempt_timestamp ON note_attempt(timestamp);"
            ]),
            Migration(version: 2, statements: [
                """
                CREATE TABLE IF NOT EXISTS mistake_queue (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    seed INTEGER NOT NULL,
                    settingsJson TEXT NOT NULL,
                    clearanceDistance INTEGER NOT NULL DEFAULT \(initialClearance),
                    questionsSinceQueued INTEGER NOT NULL DEFAULT 0,
                    queuedAt REAL NOT NULL
                );
                """,
                "CREATE INDEX IF NOT EXISTS idx_mistake_queue_queuedAt ON mistake_queue(queuedAt);"
            ]),
            Migration(version: 3, statements: [
                "ALTER TABLE mistake_queue ADD COLUMN currentClearanceDistance INTEGER NOT NULL DEFAULT \(initialClearance);"
            ]),
            Migration(version: 4, statements: [
                "ALTER TABLE melody_sequence ADD COLUMN sourceId TEXT;"
            ]),
            Migration(version: 5, statements: [
                "ALTER TABLE mistake_queue ADD COLUMN sourceName TEXT;"
            ]),
            Migration(version: 6, statements: [
                "ALTER TABLE melody_sequence ADD COLUMN sourceName TEXT;"
            ]),
            Migration(version: 7, statements: [
                "ALTER TABLE mistake_queue ADD COLUMN totalFailures INTEGER;"
            ]),
            Migration(version: 8, statements: [
                """
                CREATE TABLE IF NOT EXISTS fragment_queue (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    parentMistakeId INTEGER,
                    fromDegree INTEGER NOT NULL,
                    fromOctave INTEGER NOT NULL,
                    toDegree INTEGER NOT NULL,
                    toOctave INTEGER NOT NULL,
                    intervalSemitones INTEGER NOT NULL,
                    sourceName TEXT,
                    consecutiveCorrect INTEGER NOT NULL DEFAULT 0,
                    questionsSinceAsked INTEGER NOT NULL DEFAULT 0,
                    totalFailures INTEGER NOT NULL DEFAULT 1,
                    queuedAt REAL NOT NULL
                );
                """,
                "CREATE INDEX IF NOT EXISTS idx_fragment_queue_parent ON fragment_queue(parentMistakeId);"
            ]),
            Migration(version: 9, statements: [
                "ALTER TABLE mistake_queue ADD COLUMN clearedAt REAL;"
            ]),
            Migration(version: 10, statements: [
                // Backfill failure counts inferred from the legacy derived-minimum
                // column (min was clearance × failures; clearance has always
                // defaulted to 3). The minimum is derived at runtime now.
                "UPDATE mistake_queue SET totalFailures = MAX(1, clearanceDistance / 3) WHERE totalFailures IS NULL;",
                "ALTER TABLE mistake_queue DROP COLUMN clearanceDistance;",
                "ALTER TABLE mistake_queue RENAME COLUMN currentClearanceDistance TO currentClearance;",
                "ALTER TABLE mistake_queue RENAME COLUMN questionsSinceQueued TO questionsWaited;"
            ]),
            Migration(version: 11, statements: [
                // Fragments are always due until cleared; the spacing counter is gone.
                "ALTER TABLE fragment_queue DROP COLUMN questionsSinceAsked;"
            ]),
            Migration(version: 12, statements: [
                // The clearance setting lived only in UserDefaults, so a stored rung
                // could not be interpreted after the setting changed. Left NULL for
                // existing rows: their unit is genuinely unknown, not the default.
                "ALTER TABLE mistake_queue ADD COLUMN clearanceUnit INTEGER;"
            ]),
            Migration(version: 13, statements: [
                """
                CREATE TABLE IF NOT EXISTS mistake_clearance_event (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    mistakeId INTEGER,
                    seed INTEGER NOT NULL,
                    at REAL NOT NULL,
                    kind TEXT NOT NULL,
                    clearanceAfter INTEGER,
                    clearanceUnit INTEGER,
                    backfilled INTEGER NOT NULL DEFAULT 0
                );
                """,
                "CREATE INDEX IF NOT EXISTS idx_mistake_clearance_event_seed ON mistake_clearance_event(seed);",
                "CREATE INDEX IF NOT EXISTS idx_mistake_clearance_event_at ON mistake_clearance_event(at);"
            ]),
            Migration(version: 14, statements: [
                """
                CREATE TABLE IF NOT EXISTS sing_result (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    drill TEXT NOT NULL,
                    targetMidi INTEGER NOT NULL,
                    centerCents REAL NOT NULL,
                    zoneShare REAL NOT NULL,
                    wobbleCents REAL,
                    at REAL NOT NULL
                );
                """,
                "CREATE INDEX IF NOT EXISTS idx_sing_result_at ON sing_result(at);"
            ]),
            Migration(version: 15, statements: [
                // Skipped notes have no measurements, so those columns become nullable;
                // SQLite can only relax NOT NULL by rebuilding the table.
                "BEGIN;",
                """
                CREATE TABLE sing_result_v15 (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    outcome TEXT NOT NULL DEFAULT 'graded',
                    drill TEXT NOT NULL,
                    targetMidi INTEGER NOT NULL,
                    centerCents REAL,
                    zoneShare REAL,
                    wobbleCents REAL,
                    secondsToHold REAL,
                    at REAL NOT NULL
                );
                """,
                """
                INSERT INTO sing_result_v15 (id, drill, targetMidi, centerCents, zoneShare, wobbleCents, at)
                SELECT id, drill, targetMidi, centerCents, zoneShare, wobbleCents, at FROM sing_result;
                """,
                "DROP TABLE sing_result;",
                "ALTER TABLE sing_result_v15 RENAME TO sing_result;",
                "CREATE INDEX IF NOT EXISTS idx_sing_result_at ON sing_result(at);",
                "COMMIT;"
            ]),
            Migration(version: 16, statements: [
                // Harmony results: the interval and which side of the root the target was.
                // NULL for every other drill and for rows from before Harmony existed.
                "ALTER TABLE sing_result ADD COLUMN intervalSemitones INTEGER;",
                "ALTER TABLE sing_result ADD COLUMN direction TEXT;"
            ]),
            Migration(version: 17, statements: [
                """
                CREATE TABLE IF NOT EXISTS tunerval_answer (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    at REAL NOT NULL,
                    intervalSemitones INTEGER NOT NULL,
                    referenceMidi INTEGER NOT NULL,
                    questionCents REAL NOT NULL,
                    correctAnswer TEXT NOT NULL,
                    givenAnswer TEXT NOT NULL,
                    isCorrect INTEGER NOT NULL,
                    difficultyCents REAL NOT NULL,
                    secondsToAnswer REAL NOT NULL,
                    referenceSeconds REAL NOT NULL,
                    questionSeconds REAL NOT NULL,
                    referenceLoudness REAL NOT NULL,
                    questionLoudness REAL NOT NULL,
                    rangeLow INTEGER NOT NULL,
                    rangeHigh INTEGER NOT NULL,
                    sound TEXT NOT NULL,
                    listensAfterMiss INTEGER NOT NULL DEFAULT 0
                );
                """,
                "CREATE INDEX IF NOT EXISTS idx_tunerval_answer_at ON tunerval_answer(at);"
            ]),
            SyncSchema.migration(version: 18, setup: SyncSchema.bookkeeping, tables: SyncTable.practice),
            SyncSchema.migration(version: 19, setup: LearningSchema.tables, tables: SyncTable.learning),
            SyncSchema.migration(version: 20, setup: LessonSchema.tables, tables: []),
            Migration(version: 21, statements: LessonSchema.coveredBeats),
            Migration(version: 22, statements: LessonSchema.place),
            Migration(version: 23, statements: LessonSchema.voicing),
            Migration(version: 24, statements: LessonSchema.ink),
            Migration(version: 25, statements: LessonSchema.playAlong),
            Migration(version: 26, statements: LessonSchema.timing)
        ]
    }()
}

enum DatabaseError: Error {
    case openFailed(message: String)
    case invalidHandle
    case statementFailed(message: String)
}

nonisolated extension Database {
    static func execute(statement: String, db: OpaquePointer) throws {
        var errMsg: UnsafeMutablePointer<Int8>?
        let result = sqlite3_exec(db, statement, nil, nil, &errMsg)
        if result != SQLITE_OK {
            let message = errMsg.flatMap { String(cString: $0) } ?? "Unknown"
            sqlite3_free(errMsg)
            throw DatabaseError.statementFailed(message: message)
        }
    }

    static func userVersion(db: OpaquePointer) throws -> Int {
        var statement: OpaquePointer?
        if sqlite3_prepare_v2(db, "PRAGMA user_version;", -1, &statement, nil) != SQLITE_OK {
            throw DatabaseError.statementFailed(message: "Failed to prepare user_version pragma")
        }
        defer { sqlite3_finalize(statement) }

        if sqlite3_step(statement) == SQLITE_ROW {
            let version = sqlite3_column_int(statement, 0)
            return Int(version)
        } else {
            throw DatabaseError.statementFailed(message: "Failed to read user_version pragma")
        }
    }
}

nonisolated extension Database {
    func lastInsertedRowID(db: OpaquePointer) -> Int64 {
        sqlite3_last_insert_rowid(db)
    }

    func transaction<T>(_ block: (OpaquePointer) throws -> T) throws -> T {
        try readWrite { handle in
            try Database.execute(statement: "BEGIN IMMEDIATE;", db: handle)
            do {
                let result = try block(handle)
                try Database.execute(statement: "COMMIT;", db: handle)
                return result
            } catch {
                try? Database.execute(statement: "ROLLBACK;", db: handle)
                throw error
            }
        }
    }
}
