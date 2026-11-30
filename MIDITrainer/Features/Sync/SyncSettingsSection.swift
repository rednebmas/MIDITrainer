import SwiftUI

struct SyncSettingsSection: View {
    @EnvironmentObject private var sync: PracticeSyncModel
    @EnvironmentObject private var cards: CardsModel
    @State private var isLoggingIn = false

    var body: some View {
        Section {
            Toggle("Sync practice history", isOn: Binding(get: { sync.isEnabled || sync.isBusy }, set: toggled))
                .disabled(sync.isBusy)
                .sheet(isPresented: $isLoggingIn) { SyncLoginSheet() }
                .modifier(SyncHistoryChoiceAlert())
            SyncStatusRow()
            if sync.problem == .needsLogin {
                Button("Log In to Memory Flash") { turnOn(after: cards.recheckSession) }
            } else if sync.isEnabled {
                Button("Sync Now", action: sync.syncNow)
                    .disabled(sync.isBusy)
            }
        } header: {
            Text("Sync")
        } footer: {
            Text("Keeps your practice history, stats, mistake queue and melody settings (key, scale, source, length, tempo, octaves and degrees) the same on every device, through your Memory Flash account. Other settings stay separate on each device.")
        }
    }

    private func toggled(_ isOn: Bool) {
        guard isOn else { return sync.setEnabled(false) }
        turnOn(after: cards.restoreSession)
    }

    private func turnOn(after checkingSession: @escaping () async -> Void) {
        Task {
            await checkingSession()
            if cards.session == .signedIn {
                sync.setEnabled(true)
            } else {
                isLoggingIn = true
            }
        }
    }
}
