import SwiftUI

struct LessonSettingsSection: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    private var pageTurn: String {
        switch settingsStore.lessons.pageTurnLead {
        case 0: "Turn the page as the music gets there"
        case 1: "Turn the page 1 beat early"
        case let beats: "Turn the page \(beats) beats early"
        }
    }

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
            Stepper(pageTurn, value: $settingsStore.lessons.pageTurnLead, in: LessonSettings.pageTurnLeads)
        } header: {
            Text("Lesson page turns")
        } footer: {
            Text("While a section plays to the click, the page turns this long before the music reaches the next page. With the click off, it turns once you have played the last note on the page.")
        }
        LessonStreakSection()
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
