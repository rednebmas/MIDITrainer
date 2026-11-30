import Foundation

nonisolated extension SyncRepository {
    /// The newest melody settings recorded on any of the account's devices.
    func latestSettingsJSON() throws -> String? {
        try db.readWrite { handle in
            let sql = "SELECT settingsJson FROM synced_settings ORDER BY changedAt DESC, id DESC LIMIT 1;"
            return try SQLStatement(sql, handle).rows().first?[0].text
        }
    }

    /// Notes a settings change for the other devices. A device that hasn't joined an account
    /// records nothing: its settings are sent when it joins.
    func recordSettings(json: String, at date: Date = Date()) throws {
        try db.readWrite { handle in
            let sql = """
            INSERT INTO synced_settings (settingsJson, changedAt)
            SELECT ?1, ?2 WHERE (SELECT generation IS NOT NULL FROM sync_meta);
            """
            try SQLStatement(sql, handle).run([.text(json), .real(date.timeIntervalSince1970)])
        }
    }
}
