import SwiftUI

struct SyncStatusRow: View {
    @EnvironmentObject private var sync: PracticeSyncModel

    var body: some View {
        if let message {
            HStack {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(sync.problem == nil ? Color.secondary : Color.orange)
                Spacer()
                if sync.isBusy { ProgressView() }
            }
        }
    }

    private var message: String? {
        if sync.isBusy { return "Syncing…" }
        switch sync.problem {
        case .needsLogin: return "Log in to Memory Flash to keep syncing."
        case .historyReset: return "Another device replaced the account's history, so sync is off here. Turn it on to choose which history to keep."
        case .appUpdateRequired: return "Another device has a newer version of MIDI Trainer. Update this one to keep syncing."
        case .failed: return "Couldn't reach Memory Flash. It will try again."
        case nil: return lastSynced
        }
    }

    private var lastSynced: String? {
        guard sync.isEnabled else { return nil }
        guard let date = sync.lastSyncedAt else { return "Not synced yet." }
        return "Last synced \(date.formatted(.relative(presentation: .named)))."
    }
}
