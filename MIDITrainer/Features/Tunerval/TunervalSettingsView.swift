import SwiftUI

struct TunervalSettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    TunervalIntervalPicker()
                } label: {
                    LabeledContent("Intervals", value: intervalSummary)
                }
            }
            notesSection
            Section("Practice") {
                Toggle("Speak interval names", isOn: $settingsStore.tunerval.speaksIntervals)
                Stepper("Daily goal: \(settingsStore.tunerval.dailyGoal)", value: $settingsStore.tunerval.dailyGoal, in: 5...500, step: 5)
            }
            Section {
                Stepper("Pitch bend range: ±\(settingsStore.tunerval.pitchBendRange)", value: $settingsStore.tunerval.pitchBendRange, in: 1...24)
            } header: {
                Text("MIDI out")
            } footer: {
                Text("Semitones. Set this to match the patch's bend range on your keyboard, or the question notes will be out by the wrong amount. Sounds that ignore pitch bend can't be used.")
            }
        }
        .navigationTitle("Tunerval")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var notesSection: some View {
        Section("Notes") {
            Stepper("Lowest: \(NoteName.label(midiNote: settingsStore.tunerval.lowestNote))", value: $settingsStore.tunerval.lowestNote,
                    in: TunervalSettings.noteLimits.lowerBound...settingsStore.tunerval.highestNote)
            Stepper("Highest: \(NoteName.label(midiNote: settingsStore.tunerval.highestNote))", value: $settingsStore.tunerval.highestNote,
                    in: settingsStore.tunerval.lowestNote...TunervalSettings.noteLimits.upperBound)
            secondsSlider("Note length", value: $settingsStore.tunerval.noteSeconds, range: 0.1...2, step: 0.05)
            secondsSlider("Length variation", value: $settingsStore.tunerval.noteVariationSeconds, range: 0...2, step: 0.1)
        }
    }

    private func secondsSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading) {
            Text("\(title): \(value.wrappedValue.formatted(.number.precision(.fractionLength(2)))) s")
            Slider(value: value, in: range, step: step)
        }
    }

    private var intervalSummary: String {
        settingsStore.tunerval.sortedIntervals.map { IntervalName.label(semitones: $0) }.joined(separator: ", ")
    }
}

private struct TunervalIntervalPicker: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        List {
            row(0)
            Section("Ascending") { ForEach(1...12, id: \.self, content: row) }
            Section("Descending") { ForEach(1...12, id: \.self) { row(-$0) } }
        }
        .navigationTitle("Intervals")
    }

    private func row(_ interval: Int) -> some View {
        let selected = settingsStore.tunerval.intervals.contains(interval)
        return Button {
            toggle(interval)
        } label: {
            HStack {
                Text(IntervalName.title(semitones: interval))
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
    }

    private func toggle(_ interval: Int) {
        var intervals = settingsStore.tunerval.intervals
        if intervals.contains(interval) { intervals.remove(interval) } else { intervals.insert(interval) }
        guard !intervals.isEmpty else { return }
        settingsStore.tunerval.intervals = intervals
    }
}
