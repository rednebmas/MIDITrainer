import SwiftUI

struct SingView: View {
    @StateObject private var model: SingModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private static let readableWidth = 720.0
    private static let minimumStageHeight = 200.0
    private static let foldInset = 72.0
    private static let tallestFold = 900.0
    private static let fadeHeight = 24.0

    init(settingsStore: SettingsStore, midiService: MIDIService) {
        _model = StateObject(wrappedValue: SingModel.live(settingsStore: settingsStore, midiService: midiService))
    }

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width > geometry.size.height, verticalSizeClass == .regular {
                sideBySide(summaryWidth: geometry.size.width * 0.32)
            } else {
                stacked
            }
        }
        .background(Color.singPage.ignoresSafeArea())
        .onAppear { model.refreshProgress() }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.stop() }
        }
    }

    private func sideBySide(summaryWidth: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 16) {
                SingHeaderView(model: model)
                SingPromptView(model: model)
                SingStageView(model: model)
                SingTransportView(model: model)
            }
            ScrollView {
                VStack(spacing: 16) {
                    SingResultView(model: model)
                    history
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: summaryWidth)
        }
        .padding(20)
    }

    /// One scrolling page over the pinned controls. The stage stretches so the last note's
    /// result sits just above the fold, with the next card peeking under it.
    private var stacked: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                ScrollView {
                    page(foldHeight: min(viewport.size.height - Self.foldInset, Self.tallestFold))
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            SingTransportView(model: model)
                .overlay(alignment: .top) { transportFade }
        }
    }

    private func page(foldHeight: CGFloat) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 16) {
                SingHeaderView(model: model)
                SingPromptView(model: model)
                SingStageView(model: model)
                    .frame(minHeight: Self.minimumStageHeight)
                SingResultView(model: model)
            }
            .frame(minHeight: foldHeight, alignment: .top)
            history
        }
        .frame(maxWidth: Self.readableWidth)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .animation(.snappy(duration: 0.3), value: model.isRunning)
    }

    private var transportFade: some View {
        LinearGradient(colors: [.singPage.opacity(0), .singPage], startPoint: .top, endPoint: .bottom)
            .frame(height: Self.fadeHeight)
            .offset(y: -Self.fadeHeight)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var history: some View {
        if model.drill == .harmony {
            HarmonyIntervalsView(model: model)
        }
        SingProgressView(model: model)
    }
}
