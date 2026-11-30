import Foundation

nonisolated struct OutgoingSyncBatch {
    let batch: SyncBatch
    let changes: [Int64]
}

nonisolated extension SyncRepository {
    /// The oldest unsent changes, parents before the rows that point at them, or nil when
    /// there is nothing to send.
    func nextOutgoingBatch(limit: Int = 10_000) throws -> OutgoingSyncBatch? {
        try db.readWrite { handle in
            let meta = try SQLStatement("SELECT device, ticks, pushedTicks FROM sync_meta;", handle).rows()[0]
            let pending = "SELECT change, gid, deleted FROM sync_outbox WHERE tableName = ?1 ORDER BY change LIMIT ?2;"
            var changes: [Int64] = []
            var tables: [SyncTableChanges] = []
            for table in SyncTable.all where changes.count < limit {
                let room = RowValue.integer(Int64(limit - changes.count))
                let entries = try SQLStatement(pending, handle).rows([.text(table.name), room])
                guard !entries.isEmpty else { continue }
                changes += entries.compactMap { $0[0].integer }
                tables.append(try Self.changes(in: table, entries: entries, handle))
            }
            guard !changes.isEmpty || meta[1] != meta[2] else { return nil }
            let batch = SyncBatch(
                schema: try Database.userVersion(db: handle),
                device: Int(meta[0].integer ?? 0),
                ticks: Int(meta[1].integer ?? 0),
                tables: tables
            )
            return OutgoingSyncBatch(batch: batch, changes: changes)
        }
    }

    func markPushed(_ outgoing: OutgoingSyncBatch, seq: Int) throws {
        try db.transaction { handle in
            let delete = try SQLStatement("DELETE FROM sync_outbox WHERE change = ?1;", handle)
            for change in outgoing.changes {
                try delete.run([.integer(change)])
            }
            let sql = "UPDATE sync_meta SET pushedTicks = ?1, pushedSeq = ?2;"
            try SQLStatement(sql, handle).run([.integer(Int64(outgoing.batch.ticks)), .integer(Int64(seq))])
        }
    }

    /// A parent that no longer exists still needs a stable identity, so rows that shared it
    /// stay grouped on the other device: the global id it had if it was made here, or the
    /// one remembered (negated) when the row arrived without it.
    private static func parentGid(of column: String, in parent: String) -> String {
        let made = "(SELECT device FROM sync_meta) * \(SyncSchema.deviceMultiplier) + \(column)"
        let missing = "CASE WHEN \(column) < 0 THEN -\(column) ELSE \(made) END"
        return "CASE WHEN \(column) IS NULL THEN NULL ELSE COALESCE((SELECT gid FROM \(parent) WHERE id = \(column)), \(missing)) END"
    }

    private static func changes(in table: SyncTable, entries: [[RowValue]], _ handle: OpaquePointer) throws -> SyncTableChanges {
        let columns = try columns(of: table.name, handle)
        let expressions = columns.map { column in
            table.parents[column].map { parentGid(of: "\(table.name).\(column)", in: $0) } ?? column
        }
        let select = try SQLStatement("SELECT \(expressions.joined(separator: ", ")) FROM \(table.name) WHERE gid = ?1;", handle)
        var changes = SyncTableChanges(name: table.name, columns: columns, rows: [], deleted: [])
        for entry in entries {
            guard let gid = entry[1].integer else { continue }
            if entry[2].integer == 1 {
                changes.deleted.append(gid)
            } else {
                changes.rows += try select.rows([.integer(gid)])
            }
        }
        return changes
    }
}
