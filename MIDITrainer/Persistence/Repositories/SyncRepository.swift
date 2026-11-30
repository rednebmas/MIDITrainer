import Foundation

nonisolated struct SyncState: Equatable, Sendable {
    let deviceId: String
    let device: Int
    let generation: Int?
    let cursor: Int
    let pushedSeq: Int
    let isEnabled: Bool
    let lastSyncedAt: Date?
    let schema: Int
}


/// Local bookkeeping for syncing: which account history this device has joined, which rows
/// have changed since the last upload, and how far through the account's changes it has read.
nonisolated final class SyncRepository {
    let db: Database

    init(db: Database) {
        self.db = db
    }

    static func live() -> SyncRepository {
        do {
            return SyncRepository(db: try Database())
        } catch {
            fatalError("Failed to open database: \(error)")
        }
    }

    func state() throws -> SyncState {
        try db.readWrite { handle in
            let sql = "SELECT deviceId, device, generation, cursor, enabled, lastSyncedAt, pushedSeq FROM sync_meta;"
            let row = try SQLStatement(sql, handle).rows()[0]
            return SyncState(
                deviceId: row[0].text ?? "",
                device: Int(row[1].integer ?? 0),
                generation: row[2].integer.map(Int.init),
                cursor: Int(row[3].integer ?? 0),
                pushedSeq: Int(row[6].integer ?? 0),
                isEnabled: row[4].integer == 1,
                lastSyncedAt: row[5].double.map(Date.init(timeIntervalSince1970:)),
                schema: try Database.userVersion(db: handle)
            )
        }
    }

    func setEnabled(_ isEnabled: Bool) throws {
        try update("UPDATE sync_meta SET enabled = ?1;", [.integer(isEnabled ? 1 : 0)])
    }

    func markSynced(at date: Date = Date()) throws {
        try update("UPDATE sync_meta SET lastSyncedAt = ?1;", [.real(date.timeIntervalSince1970)])
    }

    /// Joins the account's history. Either this device's rows are all queued for upload, or
    /// they are deleted so the account's rows can take their place. The question clock starts
    /// again from zero, with every stored clock reading shifted so no wait changes.
    func enroll(generation: Int, device: Int, replacingLocalHistory: Bool) throws {
        try db.transaction { handle in
            let rebase = SyncSchema.clockedTables.map { "UPDATE \($0) SET waitingSince = waitingSince - \(SyncSchema.questionClock);" }
            try Database.execute(statement: """
            UPDATE sync_meta SET applying = 1;
            \(rebase.joined(separator: "\n"))
            DELETE FROM sync_outbox;
            DELETE FROM sync_peer_tick;
            """, db: handle)
            for table in SyncTable.all.reversed() where replacingLocalHistory {
                try Database.execute(statement: "DELETE FROM \(table.name);", db: handle)
            }
            for table in SyncTable.all where !replacingLocalHistory {
                try Self.queueEveryRow(of: table, device: device, handle)
            }
            let sql = """
            UPDATE sync_meta
            SET device = ?1, generation = ?2, cursor = 0, pushedSeq = 0, enabled = 1, ticks = 0, pushedTicks = 0, applying = 0;
            """
            try SQLStatement(sql, handle).run([.integer(Int64(device)), .integer(Int64(generation))])
        }
    }

    /// Rows made before this device had a number are given it now, so two devices that each
    /// bring their own history can never claim the same global id.
    private static func queueEveryRow(of table: SyncTable, device: Int, _ handle: OpaquePointer) throws {
        try Database.execute(statement: """
        \(SyncSchema.stampRows(of: table.name, device: device))
        INSERT INTO sync_outbox (tableName, gid) SELECT '\(table.name)', gid FROM \(table.name) ORDER BY id;
        """, db: handle)
    }

    /// Leaves the account's history, keeping this device's rows.
    func unenroll() throws {
        try db.transaction { handle in
            let sql = """
            UPDATE sync_meta SET generation = NULL, enabled = 0, cursor = 0;
            DELETE FROM sync_outbox;
            DELETE FROM sync_peer_tick;
            """
            try Database.execute(statement: sql, db: handle)
        }
    }

    func hasHistory() throws -> Bool {
        try db.readWrite { handle in
            let checks = SyncTable.answerTables.map { "EXISTS (SELECT 1 FROM \($0))" }
            return try SQLStatement("SELECT \(checks.joined(separator: " OR "));", handle).rows()[0][0].integer == 1
        }
    }

    func hasPendingChanges() throws -> Bool {
        try db.readWrite { handle in
            let sql = "SELECT EXISTS (SELECT 1 FROM sync_outbox) OR (SELECT ticks != pushedTicks FROM sync_meta);"
            return try SQLStatement(sql, handle).rows()[0][0].integer == 1
        }
    }

    func backUp(to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let path = url.path.replacingOccurrences(of: "'", with: "''")
        try db.readWrite { handle in
            try Database.execute(statement: "VACUUM INTO '\(path)';", db: handle)
        }
    }

    static func columns(of table: String, _ handle: OpaquePointer) throws -> [String] {
        try SQLStatement("PRAGMA table_info(\(table));", handle).rows().compactMap { $0[1].text }.filter { $0 != "id" }
    }

    private func update(_ sql: String, _ values: [RowValue]) throws {
        try db.readWrite { handle in
            try SQLStatement(sql, handle).run(values)
        }
    }
}
