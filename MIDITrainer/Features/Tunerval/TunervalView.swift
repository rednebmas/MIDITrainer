import SwiftUI

struct TunervalView: View {
    @StateObject private var model: TunervalModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false
    @State private var showsSettings = false

    init(settingsStore: SettingsStore, midiService: MIDIService) {
        _model = StateObject(wrappedValue: TunervalModel.live(settingsStore: settingsStore, midiService: midiService))
    }

    var body: some View {
        VStack(spacing: 24) {
            TunervalTopBar(model: model, showsSettings: $showsSettings)
            Spacer(minLength: 0)
            TunervalIntervalHeader(model: model)
            TunervalAnswerButtons(model: model)
            TunervalStatusView(model: model)
            Spacer(minLength: 0)
            TunervalPrimaryButton(model: model)
        }
        .frame(maxWidth: 520)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .background(TunervalBackground(model: model))
        .sheet(isPresented: $showsSettings, onDismiss: { model.start() }) {
            NavigationStack {
                TunervalSettingsView()
                    .toolbar { Button("Done") { showsSettings = false } }
            }
        }
        .onChange(of: showsSettings) { _, shows in
            if shows { model.stop() }
        }
        .onAppear {
            isVisible = true
            model.start()
        }
        .onDisappear {
            isVisible = false
            model.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.stop() }
            if phase == .active, isVisible, !showsSettings { model.start() }
        }
    }
}

/// The theme color, with the original's red flash on a miss.
private struct TunervalBackground: View {
    @ObservedObject var model: TunervalModel
    @State private var flash = 0.0

    var body: some View {
        TunervalTheme.color(goalDays: model.goalDays)
            .overlay(Color.red.opacity(flash))
            .animation(.easeInOut(duration: 1), value: model.goalDays)
            .ignoresSafeArea()
            .onChange(of: model.phase) { _, phase in
                guard phase == .missed else { return }
                flash = 0.8
                withAnimation(.easeOut(duration: 0.6)) { flash = 0 }
            }
    }
}
