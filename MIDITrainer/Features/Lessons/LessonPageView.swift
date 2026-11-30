import SwiftUI

/// A lesson, full screen: the page, and over it whatever is going on.
struct LessonPageView: View {
    @StateObject private var model: LessonPageModel
    @EnvironmentObject private var library: LessonLibrary
    @Environment(\.scenePhase) private var scenePhase
    @State private var scroll = ScrollPosition(edge: .top)

    /// How much of the page above the line being played stays on screen when it scrolls.
    private static let readAhead: CGFloat = 120

    init(lesson: LessonBundle, store: LessonStore, keyboard: CoreMIDIAdapter, settingsStore: SettingsStore) {
        _model = StateObject(wrappedValue: .live(lesson: lesson, store: store, keyboard: keyboard, settingsStore: settingsStore))
    }

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            GeometryReader { proxy in
                page(LessonPageLayout(container: proxy.size, aspect: model.lesson.pages[model.page - 1].aspect))
            }
            .ignoresSafeArea(.container, edges: .vertical)
            .ignoresSafeArea(.keyboard)
            LessonChromeView(model: model, close: close)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.light)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            model.leave()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.stop() }
        }
    }

    @ViewBuilder
    private func page(_ layout: LessonPageLayout) -> some View {
        if layout.scrolls {
            ScrollView(.vertical) { LessonSheetView(model: model, layout: layout) }
                .scrollPosition($scroll)
                .onChange(of: model.player.musicBar?.rect.y) { follow(model.player.musicBar, layout) }
                .onChange(of: model.page) { scroll.scrollTo(edge: .top) }
        } else {
            LessonSheetView(model: model, layout: layout).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// On a page too tall for the screen, the line being played is kept in view.
    private func follow(_ bar: LessonBar?, _ layout: LessonPageLayout) {
        guard let bar, bar.page == model.page else { return }
        withAnimation(.easeInOut(duration: 0.3)) {
            scroll.scrollTo(y: max(layout.rect(bar.rect).minY - Self.readAhead, 0))
        }
    }

    private func close() {
        model.leave()
        library.showing = nil
    }
}

/// Everything that floats over the page.
struct LessonChromeView: View {
    @ObservedObject var model: LessonPageModel
    let close: () -> Void

    var body: some View {
        ZStack {
            if let run = model.player.run, !model.showsControls {
                RunPillView(model: model, run: run)
                    .padding(.top, 30)
                    .padding(.trailing, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if let card = model.card, !model.showsMetronome {
                PassedCardView(model: model, card: card)
                    .padding(.top, 82)
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if let offer = model.offer, !model.showsControls, !model.showsMetronome {
                SlowerTempoToast(model: model, offer: offer)
                    .padding(.bottom, 26)
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if model.showsControls {
                LessonControlsView(model: model, close: close).transition(.opacity)
            }
            if model.showsMetronome {
                Color.black.opacity(0.1).ignoresSafeArea().onTapGesture { model.showsMetronome = false }
                MetronomePanel(model: model)
                    .padding(.bottom, 28)
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.35), value: model.card)
        .animation(.easeOut(duration: 0.35), value: model.offer)
        .animation(.easeOut(duration: 0.2), value: model.showsControls)
        .animation(.easeOut(duration: 0.25), value: model.showsMetronome)
    }
}
