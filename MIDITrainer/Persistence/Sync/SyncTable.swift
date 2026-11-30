import Foundation

/// A table whose rows sync between devices. `parents` maps each column holding another
/// table's local row id to that table, so the id can travel as the parent's global id.
nonisolated struct SyncTable {
    let name: String
    var parents: [String: String] = [:]

    /// Parents come before the tables that point at them.
    static let all = practice + learning

    static let learning = [SyncTable(name: "learning_deck"), SyncTable(name: "learning_progress")]

    static let practice: [SyncTable] = [
        SyncTable(name: "settings_snapshot"),
        SyncTable(name: "practice_session", parents: ["settingsSnapshotId": "settings_snapshot"]),
        SyncTable(name: "melody_sequence", parents: ["sessionId": "practice_session", "settingsSnapshotId": "settings_snapshot"]),
        SyncTable(name: "melody_note", parents: ["sequenceId": "melody_sequence"]),
        SyncTable(name: "note_attempt", parents: [
            "sessionId": "practice_session", "sequenceId": "melody_sequence", "melodyNoteId": "melody_note"
        ]),
        SyncTable(name: "mistake_queue"),
        SyncTable(name: "fragment_queue", parents: ["parentMistakeId": "mistake_queue"]),
        SyncTable(name: "mistake_clearance_event", parents: ["mistakeId": "mistake_queue"]),
        SyncTable(name: "sing_result"),
        SyncTable(name: "tunerval_answer"),
        SyncTable(name: "synced_settings")
    ]

    static let answerTables = ["note_attempt", "sing_result", "tunerval_answer"]
}
