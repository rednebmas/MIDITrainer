import SwiftUI

/// Drop-down menus for the drill and, in Harmony, the interval and direction. They live on
/// the Sing screen because they change between runs, and lock while a drill runs.
struct SingDrillMenus: View {
    @ObservedObject var model: SingModel

    var body: some View {
        HStack(spacing: 16) {
            Picker("Drill", selection: $model.drill) {
                ForEach(SingDrill.allCases) { drill in
                    Text(drill.displayName).tag(drill)
                }
            }
            .pickerStyle(.menu)

            if model.drill == .harmony {
                Menu {
                    Picker("Interval", selection: $model.harmony.interval) {
                        ForEach(HarmonyIntervalChoice.allCases) { Text($0.displayName).tag($0) }
                    }
                } label: {
                    menuLabel("Interval", model.harmony.interval.displayName)
                }
                Menu {
                    Picker("Direction", selection: $model.harmony.direction) {
                        ForEach(HarmonyDirection.allCases) { Text($0.displayName).tag($0) }
                    }
                } label: {
                    menuLabel("Direction", model.harmony.direction.displayName)
                }
            }
        }
        .disabled(model.isRunning)
    }

    private func menuLabel(_ title: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text("\(title): \(value)")
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption)
        }
    }
}
