import Foundation

/// Schema for syncing: every synced row gets a global id (`gid` = device number × 2^40 + the
/// row id it was created with), and triggers list changed rows in `sync_outbox` once the
/// device has joined an account. Rows written by a sync arrive with their `gid` already set
/// and with `applying` on, so they are never listed as local changes.
nonisolated enum SyncSchema {
    static let deviceMultiplier: Int64 = 1 << 40

    /// Questions answered on every device of the account: this device's count plus the newest
    /// count heard from each other device. A queued mistake stores the clock reading at which
    /// its wait began (`waitingSince`), so its wait is the same on every device and answering
    /// a question changes one number instead of every queued row.
    static let questionClock = "((SELECT ticks FROM sync_meta) + (SELECT COALESCE(SUM(ticks), 0) FROM sync_peer_tick))"

    /// Counts one answered question on this device.
    static let tickQuestionClock = "UPDATE sync_meta SET ticks = ticks + 1;"

    /// Tables whose rows store a reading of the question clock in `waitingSince`.
    static let clockedTables = ["mistake_queue", "learning_progress"]

    private static let tracking = "(SELECT generation IS NOT NULL AND applying = 0 FROM sync_meta)"

    /// `setup` runs first, then each table gets its `gid` column and change triggers.
    static func migration(version: Int, setup: [String], tables: [SyncTable]) -> Migration {
        Migration(version: version, statements: ["BEGIN;"] + setup + tables.flatMap(statements) + [
            "PRAGMA user_version = \(version);",
            "COMMIT;"
        ])
    }

    static let bookkeeping = [
        """
        CREATE TABLE sync_meta (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            deviceId TEXT NOT NULL,
            installationId TEXT,
            device INTEGER NOT NULL DEFAULT 0,
            generation INTEGER,
            cursor INTEGER NOT NULL DEFAULT 0,
            enabled INTEGER NOT NULL DEFAULT 0,
            applying INTEGER NOT NULL DEFAULT 0,
            ticks INTEGER NOT NULL DEFAULT 0,
            pushedTicks INTEGER NOT NULL DEFAULT 0,
            pushedSeq INTEGER NOT NULL DEFAULT 0,
            lastSyncedAt REAL
        );
        """,
        "INSERT INTO sync_meta (id, deviceId) VALUES (1, lower(hex(randomblob(16))));",
        """
        CREATE TABLE sync_outbox (
            change INTEGER PRIMARY KEY AUTOINCREMENT,
            tableName TEXT NOT NULL,
            gid INTEGER NOT NULL,
            deleted INTEGER NOT NULL DEFAULT 0
        );
        """,
        "CREATE UNIQUE INDEX idx_sync_outbox_row ON sync_outbox(tableName, gid);",
        "CREATE TABLE sync_peer_tick (device INTEGER PRIMARY KEY, ticks INTEGER NOT NULL);",
        """
        CREATE TABLE synced_settings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            settingsJson TEXT NOT NULL,
            changedAt REAL NOT NULL
        );
        """,
        // `questionsWaited` stays, unused, so a build from before this migration can still
        // open the database.
        "ALTER TABLE mistake_queue ADD COLUMN waitingSince INTEGER NOT NULL DEFAULT 0;",
        "UPDATE mistake_queue SET waitingSince = -questionsWaited;"
    ]

    private static func statements(for table: SyncTable) -> [String] {
        let name = table.name
        return [
            "ALTER TABLE \(name) ADD COLUMN gid INTEGER;",
            "UPDATE \(name) SET gid = id;",
            "CREATE UNIQUE INDEX idx_\(name)_gid ON \(name)(gid);",
            """
            CREATE TRIGGER sync_\(name)_insert AFTER INSERT ON \(name) WHEN NEW.gid IS NULL BEGIN
                UPDATE \(name) SET gid = (SELECT device FROM sync_meta) * \(deviceMultiplier) + NEW.id WHERE id = NEW.id;
                \(enqueue(name, gid: "(SELECT gid FROM \(name) WHERE id = NEW.id)", deleted: 0))
            END;
            """,
            """
            CREATE TRIGGER sync_\(name)_update AFTER UPDATE ON \(name) WHEN OLD.gid IS NOT NULL BEGIN
                \(enqueue(name, gid: "NEW.gid", deleted: 0))
            END;
            """,
            """
            CREATE TRIGGER sync_\(name)_delete AFTER DELETE ON \(name) WHEN OLD.gid IS NOT NULL BEGIN
                \(enqueue(name, gid: "OLD.gid", deleted: 1))
            END;
            """
        ]
    }

    /// Gives rows made without a device number (their `gid` is still the row id) this one.
    static func stampRows(of table: String, device: Int, column: String = "id") -> String {
        "UPDATE \(table) SET gid = \(Int64(device) * deviceMultiplier) + \(column) WHERE gid < \(deviceMultiplier);"
    }

    private static func enqueue(_ table: String, gid: String, deleted: Int) -> String {
        """
        DELETE FROM sync_outbox WHERE tableName = '\(table)' AND gid = \(gid) AND \(tracking);
                INSERT INTO sync_outbox (tableName, gid, deleted) SELECT '\(table)', \(gid), \(deleted) WHERE \(tracking);
        """
    }
}
