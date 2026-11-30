import SwiftUI

/// The drill and its options above the prompt, and Focus while a drill runs. The menus
/// change between runs, so they lock while one runs; on a narrow screen the Harmony options
/// step aside to leave the room to the graph.
struct SingHeaderView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                drillMenu
                harmonyMenus
                Spacer(minLength: 8)
                focusButton
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    drillMenu
                    Spacer(minLength: 8)
                    focusButton
                }
                if !model.isRunning {
                    HStack(spacing: 8) { harmonyMenus }
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: model.isRunning)
    }

    private var drillMenu: some View {
        SingMenuPill(title: "Drill", selection: $model.drill, options: SingDrill.allCases, name: \.displayName)
            .disabled(model.isRunning)
    }

    @ViewBuilder
    private var harmonyMenus: some View {
        if model.drill == .harmony {
            Group {
                SingMenuPill(
                    title: "Interval", selection: $model.harmony.interval,
                    options: HarmonyIntervalChoice.allCases, name: \.displayName
                )
                SingMenuPill(
                    title: "Direction", selection: $model.harmony.direction,
                    options: HarmonyDirection.allCases, name: \.displayName
                )
            }
            .disabled(model.isRunning)
        }
    }

    @ViewBuilder
    private var focusButton: some View {
        if model.isRunning {
            SingFocusButton(model: model)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
        }
    }
}

/// A capsule that shows the current choice and opens a menu of the others.
struct SingMenuPill<Option: Hashable & Identifiable>: View {
    let title: String
    @Binding var selection: Option
    let options: [Option]
    let name: (Option) -> String

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options) { Text(name($0)).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(name(selection))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .singPill()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(name(selection))")
        }
        .tint(.primary)
        .opacity(isEnabled ? 1 : 0.5)
    }
}
