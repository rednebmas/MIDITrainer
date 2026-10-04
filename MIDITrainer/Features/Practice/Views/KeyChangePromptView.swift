import SwiftUI

/// Friendly card shown when the app is opened after a multi-day break,
/// offering to shuffle the practice key so the ear stays on intervals
/// instead of memorized note names.
struct KeyChangePromptView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @State private var shuffledKey: Key?

    var body: some View {
        ZStack {
            if settingsStore.shouldPromptKeyChange {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .transition(.opacity)

                card
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: settingsStore.shouldPromptKeyChange)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: shuffledKey?.root)
        .onChange(of: settingsStore.shouldPromptKeyChange) { _, isShowing in
            if isShowing { shuffledKey = nil }
        }
    }

    private var card: some View {
        VStack(spacing: 18) {
            Text(shuffledKey == nil ? "👋" : "🎹")
                .font(.system(size: 46))

            Text(shuffledKey == nil ? "Welcome back!" : "Now in \(keyName(shuffledKey!))")
                .font(.system(size: 28, weight: .heavy, design: .rounded))

            if shuffledKey == nil {
                Text("It's been a few days — switching keys keeps your ear on the intervals instead of the note names. Want a fresh key?")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                buttons
            } else {
                Text("Fresh ears, fresh key. Have a great session!")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(36)
        .frame(maxWidth: 440)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
        .padding(40)
    }

    private var buttons: some View {
        HStack(spacing: 14) {
            Button {
                settingsStore.dismissKeyChangePrompt()
            } label: {
                Text("Keep \(keyName(settingsStore.settings.key))")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.primary.opacity(0.08), in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                shuffledKey = settingsStore.shuffleKey()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                    settingsStore.dismissKeyChangePrompt()
                }
            } label: {
                Label("Shuffle key", systemImage: "shuffle")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing),
                        in: Capsule()
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    private func keyName(_ key: Key) -> String {
        "\(key.root.displayName) \(settingsStore.settings.scaleType.storageKey.capitalized)"
    }
}
