import SwiftUI

/// How many clean passes in a row are marked in a lesson.
struct LessonStreakSection: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    private var goal: String {
        switch settingsStore.lessons.streakGoal {
        case 0: "No chime for clean passes in a row"
        case 1: "Chime after every clean pass"
        case let passes: "Chime after \(passes) clean passes in a row"
        }
    }

    var body: some View {
        Section {
            Stepper(goal, value: $settingsStore.lessons.streakGoal, in: LessonSettings.streakGoals)
        } header: {
            Text("Lesson streaks")
        } footer: {
            Text("While a section or bars on repeat play, a chime sounds from this device and a note shows the count, each time you play it clean this many times in a row. A pass that falls short starts the count again. The chime is a rising run on the chord of the music you are playing.")
        }
    }
}
