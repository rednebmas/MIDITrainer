import Foundation

/// A device number must belong to one database on one install. A database that was replaced,
/// restored from a backup, or copied to a new device gives its number up, reads the account's
/// changes again from the start, and is given a new number at its next sync.
nonisolated extension SyncRepository {
    /// Notes which install this database is on, giving up the device number if it has moved.
    func noteInstallation(_ installationId: String) throws {
        let known = try db.readWrite { handle in
            try SQLStatement("SELECT installationId FROM sync_meta;", handle).rows()[0][0].text
        }
        if let known, known != installationId { try forgetDeviceIdentity() }
        try db.readWrite { handle in
            try SQLStatement("UPDATE sync_meta SET installationId = ?1;", handle).run([.text(installationId)])
        }
    }

    /// The questions already uploaded under the old number stay counted under it, and the
    /// ones not yet uploaded carry over to the new number, so the question clock doesn't move.
    func forgetDeviceIdentity() throws {
        try db.transaction { handle in
            try Database.execute(statement: """
            INSERT OR REPLACE INTO sync_peer_tick (device, ticks) SELECT device, pushedTicks FROM sync_meta WHERE device != 0;
            UPDATE sync_meta SET ticks = ticks - pushedTicks, pushedTicks = 0 WHERE device != 0;
            UPDATE sync_meta SET deviceId = lower(hex(randomblob(16))), device = 0, cursor = 0, pushedSeq = 0;
            """, db: handle)
        }
    }

    func assignDevice(_ device: Int) throws {
        try db.transaction { handle in
            try Database.execute(statement: "UPDATE sync_meta SET applying = 1;", db: handle)
            for table in SyncTable.all {
                try Database.execute(statement: SyncSchema.stampRows(of: table.name, device: device), db: handle)
            }
            try Database.execute(statement: SyncSchema.stampRows(of: "sync_outbox", device: device, column: "gid"), db: handle)
            try SQLStatement("UPDATE sync_meta SET device = ?1, applying = 0;", handle).run([.integer(Int64(device))])
        }
    }
}
