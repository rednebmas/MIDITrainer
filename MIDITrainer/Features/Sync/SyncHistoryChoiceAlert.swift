import SwiftUI

/// Asks which history to keep when both the account and this device have one.
struct SyncHistoryChoiceAlert: ViewModifier {
    @EnvironmentObject private var sync: PracticeSyncModel

    func body(content: Content) -> some View {
        content.alert("This account already has practice history", isPresented: isChoosing, presenting: sync.pendingChoice) { _ in
            Button("Use the Account's History", role: .destructive) { sync.choose(.account) }
            Button("Use This Device's History", role: .destructive) { sync.choose(.thisDevice) }
            Button("Cancel", role: .cancel, action: sync.cancelChoice)
        } message: { enrollment in
            Text(message(for: enrollment))
        }
    }

    private var isChoosing: Binding<Bool> {
        Binding(get: { sync.pendingChoice != nil }, set: { if !$0 { sync.cancelChoice() } })
    }

    private func message(for enrollment: SyncEnrollment) -> String {
        let names = enrollment.otherDeviceNames
        let source = names.isEmpty ? "another device" : names.joined(separator: ", ")
        return "It came from \(source), and this device has history of its own. Only one can be kept, and the other is replaced. "
            + "If you keep this device's, your other devices will ask the same question at their next sync."
    }
}
