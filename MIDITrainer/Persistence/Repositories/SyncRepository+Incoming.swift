import Foundation

nonisolated extension SyncRepository {
    /// Writes another device's changes. A row this device has changed and not yet uploaded
    /// is left alone: its upload comes later, so it wins.
    func apply(_ batch: SyncBatch, seq: Int) throws {
        try db.transaction { handle in
            try Database.execute(statement: "UPDATE sync_meta SET applying = 1;", db: handle)
            try Self.applyTicks(batch, handle)
            for table in SyncTable.all {
                guard let changes = batch.tables.first(where: { $0.name == table.name }) else { continue }
                try Self.apply(changes, to: table, handle)
            }
            try SQLStatement("UPDATE sync_meta SET applying = 0, cursor = ?1;", handle).run([.integer(Int64(seq))])
        }
    }

    func advanceCursor(to seq: Int) throws {
        try db.readWrite { handle in
            try SQLStatement("UPDATE sync_meta SET cursor = ?1;", handle).run([.integer(Int64(seq))])
        }
    }

    private static func applyTicks(_ batch: SyncBatch, _ handle: OpaquePointer) throws {
        let sql = """
        INSERT INTO sync_peer_tick (device, ticks) VALUES (?1, ?2)
        ON CONFLICT(device) DO UPDATE SET ticks = MAX(ticks, excluded.ticks);
        """
        try SQLStatement(sql, handle).run([.integer(Int64(batch.device)), .integer(Int64(batch.ticks))])
    }

    private static func apply(_ changes: SyncTableChanges, to table: SyncTable, _ handle: OpaquePointer) throws {
        let local = try columns(of: table.name, handle)
        let shared = changes.columns.enumerated().filter { local.contains($0.element) }
        guard shared.contains(where: { $0.element == "gid" }) else { return }
        let upsert = try SQLStatement(upsertSQL(table, shared.map(\.element)), handle)
        for row in changes.rows where row.count == changes.columns.count {
            try upsert.run(shared.map { row[$0.offset] })
        }
        let delete = try SQLStatement("DELETE FROM \(table.name) WHERE gid = ?1 AND \(notPending(table, parameter: 1));", handle)
        for gid in changes.deleted {
            try delete.run([.integer(gid)])
        }
    }

    private static func upsertSQL(_ table: SyncTable, _ names: [String]) -> String {
        let values = names.enumerated().map { value(for: $1, in: table, parameter: $0 + 1) }
        let gidParameter = (names.firstIndex(of: "gid") ?? 0) + 1
        let updates = names.filter { $0 != "gid" }.map { "\($0) = excluded.\($0)" }
        return """
        INSERT INTO \(table.name) (\(names.joined(separator: ", ")))
        SELECT \(values.joined(separator: ", "))
        WHERE \(notPending(table, parameter: gidParameter))
        ON CONFLICT(gid) DO UPDATE SET \(updates.joined(separator: ", "));
        """
    }

    /// A parent missing here keeps a stable stand-in id: the row id it had if this device made
    /// it, or else its negated global id, which matches no local row.
    private static func value(for column: String, in table: SyncTable, parameter: Int) -> String {
        guard let parent = table.parents[column] else { return "?\(parameter)" }
        let gid = "?\(parameter)"
        let multiplier = SyncSchema.deviceMultiplier
        let lookup = "(SELECT id FROM \(parent) WHERE gid = \(gid))"
        let madeHere = "\(gid) / \(multiplier) = (SELECT device FROM sync_meta)"
        let missing = "CASE WHEN \(madeHere) THEN \(gid) % \(multiplier) ELSE -\(gid) END"
        return "CASE WHEN \(gid) IS NULL THEN NULL ELSE COALESCE(\(lookup), \(missing)) END"
    }

    private static func notPending(_ table: SyncTable, parameter: Int) -> String {
        "NOT EXISTS (SELECT 1 FROM sync_outbox WHERE tableName = '\(table.name)' AND gid = ?\(parameter))"
    }
}
