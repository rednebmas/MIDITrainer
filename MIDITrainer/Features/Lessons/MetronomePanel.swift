import SwiftUI

/// The metronome: tempo, which beats click, what the clicks fall on, the tests, and where the sound comes from.
struct MetronomePanel: View {
    @ObservedObject var model: LessonPageModel
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var settings: Binding<MetronomeSettings> { model.metronomeSettings }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            tempo
            MetronomeBeatsView(model: model)
            choices
        }
        .foregroundStyle(LessonInk.ink)
        .padding(.horizontal, sizeClass == .compact ? 18 : 28)
        .padding(.top, 24)
        .padding(.bottom, sizeClass == .compact ? 20 : 28)
        .frame(maxWidth: 720)
        .lessonGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Metronome").font(.system(size: 20, weight: .bold))
            Button(action: model.toggleMetronomeAlone) {
                GelDisc(symbol: model.isClickSounding ? "stop.fill" : "play.fill", size: 36, symbolSize: 13)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.isClickSounding ? "Stop the click" : "Start the click")
            Spacer()
            Button { model.showsMetronome = false } label: {
                Text("Done").font(.system(size: 16, weight: .semibold)).padding(.horizontal, 18).frame(height: 44)
            }
            .buttonStyle(WellButtonStyle(isDark: true, radius: 22))
        }
    }

    private var tempo: some View {
        HStack(spacing: 28) {
            step("minus", by: -LessonPageModel.tempoStep, label: "Slower")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(model.tempo)").font(LessonInk.rounded(72)).monospacedDigit()
                Text("bpm").font(LessonInk.rounded(18, .semibold)).foregroundStyle(LessonInk.soft)
            }
            step("plus", by: LessonPageModel.tempoStep, label: "Faster")
        }
        .frame(maxWidth: .infinity)
    }

    private func step(_ symbol: String, by amount: Int, label: String) -> some View {
        Button { model.shiftTempo(by: amount) } label: {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).frame(width: 64, height: 56)
        }
        .buttonStyle(WellButtonStyle(radius: 16))
        .accessibilityLabel(label)
    }

    private var choices: some View {
        let layout = sizeClass == .compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            MetronomeChoice(title: "Clicks on", selection: settings.clicksPerBeat, options: [(1, "Quarter notes"), (2, "Eighth notes")])
            MetronomeChoice(title: "Test", selection: settings.test, options: [
                (.none, "None"), (.dropout, "Dropout: 2 bars on, 2 bars silent"), (.fading, "Fading click"), (.countIn, "Count-in only")
            ])
            MetronomeChoice(title: "Sound from", selection: settings.sound, options: [
                (.midi, model.metronome.outputName ?? "MIDI keyboard (none connected)"),
                (.speaker, "\(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone") speaker")
            ])
        }
    }
}

/// The beats of the bar as circles: a filled beat clicks, an empty one is silent.
struct MetronomeBeatsView: View {
    @ObservedObject var model: LessonPageModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("Beats that click").font(.system(size: 15, weight: .semibold))
                Spacer()
                count("minus", by: -1, label: "Fewer beats in the bar")
                Text("\(model.clickPattern.count) in a bar").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                count("plus", by: 1, label: "More beats in the bar")
            }
            HStack(spacing: 14) {
                ForEach(model.clickPattern.indices, id: \.self) { index in
                    beat(index)
                }
            }
            Text("Tap a beat to silence it. Filled beats click.").font(.system(size: 14)).foregroundStyle(LessonInk.soft)
        }
    }

    private func count(_ symbol: String, by amount: Int, label: String) -> some View {
        Button { model.changeBeatCount(by: amount) } label: {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(WellButtonStyle())
        .accessibilityLabel(label)
    }

    private func beat(_ index: Int) -> some View {
        let clicks = model.clickPattern[index]
        return Button { model.toggleBeat(index) } label: {
            Text("\(index + 1)")
                .font(LessonInk.rounded(24))
                .foregroundStyle(clicks ? Color.white : LessonInk.ink)
                .frame(maxWidth: 64, maxHeight: 64)
                .aspectRatio(1, contentMode: .fit)
                .background(clicks ? LessonInk.ink : Color.white, in: Circle())
                .overlay(Circle().strokeBorder(LessonInk.ink, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Beat \(index + 1), \(clicks ? "clicks" : "silent")")
    }
}

/// A labelled choice in the metronome, drawn like the mockup's select boxes.
struct MetronomeChoice<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, name: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 15, weight: .semibold))
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(options, id: \.value) { Text($0.name).tag($0.value) }
                }
            } label: {
                HStack {
                    Text(options.first { $0.value == selection }?.name ?? "").font(.system(size: 16)).lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(LessonInk.ink)
                .padding(.horizontal, 10)
                .frame(height: 44)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(hex: "8e8e93"), lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
