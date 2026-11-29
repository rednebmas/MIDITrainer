import SwiftUI

/// Drop-down menu for the drill. It lives on the Sing screen because it changes between
/// runs, and locks while a drill runs.
struct SingDrillPicker: View {
    @ObservedObject var model: SingModel

    var body: some View {
        Picker("Drill", selection: $model.drill) {
            ForEach(SingDrill.allCases) { drill in
                Text(drill.displayName).tag(drill)
            }
        }
        .pickerStyle(.menu)
        .disabled(model.isRunning)
    }
}

/// Drop-down menus for the Harmony interval and direction. Empty in the other drills.
struct SingHarmonyMenus: View {
    @ObservedObject var model: SingModel

    var body: some View {
        if model.drill == .harmony {
            Group {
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
            .disabled(model.isRunning)
        }
    }

    private func menuLabel(_ title: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text("\(title): \(value)")
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption)
        }
    }
}
