import SwiftUI

struct LessonSettingsSection: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        Section {
            Stepper(
                "Click on the One: \(NoteName.label(midiNote: settingsStore.lessons.oneKey))",
                value: $settingsStore.lessons.oneKey, in: LessonSettings.clickKeys
            )
            Stepper(
                "Click on other beats: \(NoteName.label(midiNote: settingsStore.lessons.beatKey))",
                value: $settingsStore.lessons.beatKey, in: LessonSettings.clickKeys
            )
        } header: {
            Text("Lessons")
        } footer: {
            Text("When the lesson metronome sounds on a MIDI keyboard, it plays these keys, on the melody channel. Pick keys that make a click on yours.")
        }
        Section {
            KeyboardKeyRow(title: "Faster", key: $settingsStore.lessons.fasterKey)
            KeyboardKeyRow(title: "Slower", key: $settingsStore.lessons.slowerKey)
        } header: {
            Text("Lesson tempo keys")
        } footer: {
            Text("With a lesson open, these keys of your MIDI keyboard change the tempo of the section you are on by \(LessonPageModel.tempoStep). They are not counted as notes you played.")
        }
    }
}
