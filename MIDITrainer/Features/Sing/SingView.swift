import SwiftUI

struct SingView: View {
    @StateObject private var model: SingModel
    @Environment(\.scenePhase) private var scenePhase

    init(settingsStore: SettingsStore) {
        _model = StateObject(wrappedValue: SingModel.live(settingsStore: settingsStore))
    }

    var body: some View {
        GeometryReader { geometry in
            let isWide = geometry.size.width > geometry.size.height
            VStack(spacing: 16) {
                controls
                if isWide {
                    HStack(alignment: .top, spacing: 20) {
                        practiceColumn
                        summaryColumn.frame(width: geometry.size.width * 0.32, alignment: .top)
                    }
                } else {
                    practiceColumn
                    summaryColumn.frame(height: geometry.size.height * 0.34, alignment: .top)
                }
            }
            .padding(20)
        }
        .onAppear { model.refreshProgress() }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.stop() }
        }
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Picker("Drill", selection: $model.drill) {
                ForEach(SingDrill.allCases) { drill in
                    Text(drill.displayName).tag(drill)
                }
            }
            .pickerStyle(.menu)
            .disabled(model.isRunning)

            Spacer()

            if model.isRunning {
                Group {
                    Button("Replay", systemImage: "speaker.wave.2.fill") { model.replay() }
                    Button("Skip", systemImage: "forward.end.fill") { model.skip() }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(model.phase != .sing)
            }

            Button(model.isRunning ? "Stop" : "Start") {
                if model.isRunning { model.stop() } else { model.start() }
            }
            .buttonStyle(.borderedProminent)
            .tint(model.isRunning ? .red : .accentColor)
            .controlSize(.large)
        }
    }

    private var practiceColumn: some View {
        VStack(spacing: 12) {
            SingPromptView(model: model)
            SingHoldView(model: model)
            SingPitchGraphView(model: model)
            StraightnessMeterView(model: model)
        }
    }

    private var summaryColumn: some View {
        VStack(spacing: 20) {
            SingResultView(model: model)
            SingProgressView(model: model)
        }
    }
}
