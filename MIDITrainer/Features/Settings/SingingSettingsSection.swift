import SwiftUI

struct SingingSettingsSection: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        Section("Singing") {
            Stepper(
                "Lowest note: \(NoteName.label(midiNote: settingsStore.singingRangeLow))",
                value: $settingsStore.singingRangeLow,
                in: PianoSamplePlayer.sampledNotes.lowerBound...(settingsStore.singingRangeHigh - 1)
            )
            Stepper(
                "Highest note: \(NoteName.label(midiNote: settingsStore.singingRangeHigh))",
                value: $settingsStore.singingRangeHigh,
                in: (settingsStore.singingRangeLow + 1)...PianoSamplePlayer.sampledNotes.upperBound
            )
            VStack(alignment: .leading) {
                Text("Hold to advance: \(settingsStore.singingHoldSeconds.formatted(.number.precision(.fractionLength(2)))) s")
                Slider(value: $settingsStore.singingHoldSeconds, in: 0.5...3, step: 0.25)
            }
            Text("The next note comes once you've held this one inside ±25 cents for this long.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
