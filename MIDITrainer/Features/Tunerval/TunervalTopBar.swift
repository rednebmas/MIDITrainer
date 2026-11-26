import SwiftUI

struct TunervalTopBar: View {
    @ObservedObject var model: TunervalModel
    @Binding var showsSettings: Bool

    var body: some View {
        HStack {
            Button("Settings", systemImage: "gearshape.fill") { showsSettings = true }
                .labelStyle(.iconOnly)
            Spacer()
            TunervalGoalRing(model: model)
            Spacer()
            soundMenu
        }
        .font(.title2)
        .tint(.white)
    }

    private var soundMenu: some View {
        Menu {
            Picker("Sound", selection: Binding(get: { model.usesMIDI ? .midi : .sine }, set: model.setSound)) {
                Label("Sine wave", systemImage: "waveform").tag(TunervalSound.sine)
                if let name = model.midiOutputName {
                    Label("MIDI: \(name)", systemImage: "pianokeys").tag(TunervalSound.midi)
                }
            }
        } label: {
            Label("Sound", systemImage: model.usesMIDI ? "pianokeys" : "waveform")
                .labelStyle(.iconOnly)
        }
    }
}

private struct TunervalGoalRing: View {
    @ObservedObject var model: TunervalModel

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: 5)
            Circle()
                .trim(from: 0, to: min(model.goalProgress, 1))
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut, value: model.goalProgress)
            Text("\(model.answersToday)/\(model.settings.dailyGoal)")
                .font(.caption.monospacedDigit().weight(.semibold))
        }
        .frame(width: 56, height: 56)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.answersToday) of \(model.settings.dailyGoal) answers today")
    }
}
