import SwiftUI

struct KeyboardSettingsSection: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        Section {
            Toggle("Play keyboard through this device", isOn: $settingsStore.keyboardPlayThrough)
        } header: {
            Text("Keyboard")
        } footer: {
            Text("Sounds the keys you play on a MIDI keyboard with the app's piano, even while another app is open or the screen is locked. Leave it off for a keyboard that makes its own sound.")
        }
    }
}
