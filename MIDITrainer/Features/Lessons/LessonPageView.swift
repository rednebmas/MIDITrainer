import SwiftUI

/// A lesson, full screen: the page, and over it whatever is going on.
struct LessonPageView: View {
    @StateObject private var model: LessonPageModel
    @EnvironmentObject private var library: LessonLibrary
    @Environment(\.scenePhase) private var scenePhase
    @State private var scroll = ScrollPosition(edge: .top)
    @State private var seen = LessonWindow.Seen()

    init(lesson: LessonBundle, store: LessonStore, keyboard: CoreMIDIAdapter, settingsStore: SettingsStore) {
        _model = StateObject(wrappedValue: .live(lesson: lesson, store: store, keyboard: keyboard, settingsStore: settingsStore))
    }

    var body: some View {
        ZStack {
            LessonInk.paper.ignoresSafeArea()
            GeometryReader { proxy in
                page(LessonPageLayout(container: proxy.size, aspect: model.lesson.pages[model.page - 1].aspect))
            }
            .ignoresSafeArea(.container, edges: .vertical)
            .ignoresSafeArea(.keyboard)
            LessonChromeView(model: model, close: close)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            model.arrive()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            model.leave()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.pause() }
            if phase == .active { model.arrive() }
        }
    }

    @ViewBuilder
    private func page(_ layout: LessonPageLayout) -> some View {
        if layout.scrolls {
            ScrollView(.vertical) { LessonSheetView(model: model, layout: layout) }
                .scrollPosition($scroll)
                .onScrollGeometryChange(for: LessonWindow.self) { LessonWindow($0) } action: { see($1) }
                .onReceive(model.steps) { step($0, layout) }
                .onChange(of: model.player.musicBar?.rect.y) { follow(model.player.musicBar, layout) }
                .onChange(of: model.page) { old, _ in arrive(from: old, layout) }
                .onAppear { scroll.scrollTo(y: model.top * layout.pageSize.height) }
        } else {
            LessonSheetView(model: model, layout: layout).frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear { see(nil) }
                .onReceive(model.steps, perform: model.turn)
        }
    }

    /// What is showing changed. The model is told how far down the page it is, to open there the next time.
    private func see(_ window: LessonWindow?) {
        seen.window = window
        model.scrolled(to: window?.share ?? 0)
    }

    /// A step shows the next part of a page too tall for the screen, and turns the page at its end. Until the
    /// scroll view has said where it is, it is at the top.
    private func step(_ direction: Int, _ layout: LessonPageLayout) {
        if let top = window(layout).step(direction) { glide(to: top) } else { model.turn(by: direction) }
    }

    private func window(_ layout: LessonPageLayout) -> LessonWindow {
        seen.window ?? LessonWindow(height: layout.container.height, pageHeight: layout.pageSize.height)
    }

    private func glide(to top: CGFloat) {
        withAnimation(.easeInOut(duration: 0.3)) { scroll.scrollTo(y: top) }
    }

    /// On a page too tall for the screen, the page moves only when the line about to be played is cut off.
    private func follow(_ bar: LessonBar?, _ layout: LessonPageLayout) {
        guard let bar, bar.page == model.page else { return }
        if let top = window(layout).top(following: layout.rect(bar.rect), of: music(on: bar.page, layout)) { glide(to: top) }
    }

    /// A new page shows the line being played, or its top, or its end when he came back to it.
    private func arrive(from old: Int, _ layout: LessonPageLayout) {
        if let bar = model.player.musicBar, bar.page == model.page {
            glide(to: LessonWindow.top(showing: layout.rect(bar.rect), of: music(on: bar.page, layout), height: layout.container.height))
        } else {
            scroll.scrollTo(edge: model.page < old ? .bottom : .top)
        }
    }

    private func music(on page: Int, _ layout: LessonPageLayout) -> [CGRect] {
        (model.player.run?.bars ?? []).filter { $0.page == page }.map { layout.rect($0.rect) }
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
            pills
            if let card = model.card, !model.showsMetronome, !model.showsTime {
                PassedCardView(model: model, card: card)
                    .padding(.top, 82)
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if let offer = model.offer, !model.showsControls, !model.showsMetronome, !model.showsTime {
                SlowerTempoToast(model: model, offer: offer)
                    .padding(.bottom, 26)
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if model.card == nil, !model.showsControls, !model.showsMetronome, !model.showsTime {
                StreakToast(model: model)
                    .padding(.bottom, 18)
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .bottom)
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
            if model.showsTime {
                Color.black.opacity(0.1).ignoresSafeArea().onTapGesture { model.showsTime = false }
                LessonTimePanel(model: model)
                    .padding(.top, 76)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(BarSelectionView.fade, value: model.selection == nil)
        .animation(.easeOut(duration: 0.35), value: model.card)
        .animation(.easeOut(duration: 0.35), value: model.offer)
        .animation(.easeOut(duration: 0.2), value: model.showsControls)
        .animation(.easeOut(duration: 0.25), value: model.showsMetronome)
        .animation(.easeOut(duration: 0.25), value: model.showsTime)
    }

    /// The pills at the top share one row, so the Pencil's is in the middle of what the one at the right
    /// leaves and never under it.
    private var pills: some View {
        HStack(alignment: .top, spacing: 12) {
            if !model.showsControls {
                InkPillView(model: model)
                    .padding(.top, 30)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity)
            }
            if let run = model.player.run, !model.showsControls {
                RunPillView(model: model, run: run)
                    .padding(.top, 30)
                    .padding(.trailing, 12)
            } else if let selection = model.selection, let section = model.selectedSection, model.player.run == nil {
                RepeatPillView(model: model, selection: selection, section: section)
                    .padding(.top, model.showsControls ? 76 : 30)
                    .padding(.trailing, 12)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}
