import SwiftUI

struct SyncLoginSheet: View {
    @EnvironmentObject private var sync: PracticeSyncModel
    @EnvironmentObject private var cards: CardsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CardsLoginView(model: cards)
                .navigationTitle("Memory Flash")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
        }
        .onChange(of: cards.session) { _, session in
            guard session == .signedIn else { return }
            dismiss()
            sync.setEnabled(true)
        }
    }
}
