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
                page(LessonPageLayout(container: proxy.size, aspect: model.lesson.pages[model.page - 1].aspect, zoom: model.zoom))
            }
            .ignoresSafeArea(.container, edges: .vertical)
            .ignoresSafeArea(.keyboard)
            LessonChromeView(model: model, close: close)
            #if DEBUG
            GazeOverlay(model: model)
            #endif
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

    /// The page in a scroll view: it scrolls where it is taller than the screen, and every way once he has
    /// zoomed into it. A page that fits is centered and stays put.
    private func page(_ layout: LessonPageLayout) -> some View {
        ScrollView(layout.zoom > 1 ? [.horizontal, .vertical] : .vertical) {
            PinchedPage(pinch: model.pinch, layout: layout, seen: seen, page: LessonSheetView(model: model, layout: layout))
                .frame(minHeight: layout.container.height)
        }
        .scrollDisabled(!layout.scrolls)
        .scrollPosition($scroll)
        .onScrollGeometryChange(for: LessonWindow.self) { LessonWindow($0) } action: { see(layout.scrolls ? $1 : nil) }
        .onReceive(model.steps) { step($0, layout) }
        .onReceive(model.zooms) { hold($0.anchor, moved: $0.travel, from: $0.from, layout) }
        .onChange(of: model.player.musicBar?.rect.y) { follow(model.player.musicBar, layout) }
        .onChange(of: model.page) { old, _ in arrive(from: old, layout) }
        .onAppear { open(layout) }
    }

    private func open(_ layout: LessonPageLayout) {
        if layout.scrolls { move(to: model.top * layout.pageSize.height) } else { see(nil) }
    }

    /// The page is laid out at a new size. The point he pinched about stays where his fingers left it on the screen.
    private func hold(_ anchor: CGPoint, moved travel: CGSize, from zoom: Double, _ layout: LessonPageLayout) {
        let old = LessonPageLayout(container: layout.container, aspect: layout.aspect, zoom: zoom)
        let new = LessonPageLayout(container: layout.container, aspect: layout.aspect, zoom: model.zoom)
        scroll.scrollTo(point: new.corner(keeping: anchor, from: old, at: seen.corner, moved: travel))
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
        withAnimation(.easeInOut(duration: 0.3)) { move(to: top) }
    }

    /// The page moves up or down. One he has zoomed into stays as far across as it was.
    private func move(to top: CGFloat) {
        scroll.scrollTo(point: CGPoint(x: seen.window?.left ?? 0, y: top))
    }

    /// On a page too tall for the screen, the page moves only when the line about to be played is cut off.
    private func follow(_ bar: LessonBar?, _ layout: LessonPageLayout) {
        guard let bar, bar.page == model.page, layout.scrolls else { return }
        if let top = window(layout).top(following: line(of: bar, layout), of: music(on: bar.page, layout)) { glide(to: top) }
    }

    /// A new page shows the line being played, or its top, or its end when he came back to it.
    private func arrive(from old: Int, _ layout: LessonPageLayout) {
        guard layout.scrolls else { return }
        if let bar = model.player.musicBar, bar.page == model.page {
            glide(to: LessonWindow.top(showing: line(of: bar, layout), of: music(on: bar.page, layout), height: layout.container.height))
        } else {
            move(to: model.page < old ? max(layout.pageSize.height - window(layout).height, 0) : 0)
        }
    }

    /// The line a bar is on, as the page follows it: down to the ticks under it where his timing is drawn,
    /// so that they are never left below the foot of the screen.
    private func line(of bar: LessonBar, _ layout: LessonPageLayout) -> CGRect {
        let staves = layout.rect(bar.rect)
        guard let run = model.player.run, run.showsTiming,
              let bottom = run.section.ticksBottom(ofLine: bar.rect, onPage: bar.page) else { return staves }
        return staves.union(CGRect(x: staves.minX, y: bottom * layout.pageSize.height, width: staves.width, height: 0))
    }

    private func music(on page: Int, _ layout: LessonPageLayout) -> [CGRect] {
        (model.player.run?.bars ?? []).filter { $0.page == page }.map { layout.rect($0.rect) }
    }

    private func close() {
        model.leave()
        library.showing = nil
    }
}

/// The page as his two fingers stretch it and carry it. Only this is redrawn while they move: the page is laid
/// out at its new size, where they left it, once they lift.
private struct PinchedPage<Page: View>: View {
    @ObservedObject var pinch: LessonPinch
    let layout: LessonPageLayout
    let seen: LessonWindow.Seen
    let page: Page

    var body: some View {
        page.scaleEffect(pinch.stretch, anchor: UnitPoint(x: pinch.anchor.x, y: pinch.anchor.y))
            .offset(shift)
    }

    /// The stretched page lies where it will be laid out, so it never goes past an edge his fingers carry it to.
    private var shift: CGSize {
        guard pinch.isOn else { return .zero }
        var stretched = layout
        stretched.zoom *= pinch.stretch
        return stretched.shift(keeping: pinch.anchor, from: layout, at: seen.corner, moved: pinch.travel)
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
            if !model.showsControls, !model.showsMetronome, !model.showsTime {
                GeometryReader { proxy in
                    let insets = proxy.safeAreaInsets
                    let screen = CGSize(width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom)
                    toasts(atTheTop: model.ticksAreAtTheFoot(of: screen)).frame(width: proxy.size.width, height: proxy.size.height)
                }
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

    /// The toasts stand at the foot of the screen, and under the pills at the top while his timing is drawn
    /// at the foot, so that neither is over the ticks he is reading.
    @ViewBuilder
    private func toasts(atTheTop: Bool) -> some View {
        let edge: Edge = atTheTop ? .top : .bottom
        let place = Alignment(horizontal: .center, vertical: atTheTop ? .top : .bottom)
        if let offer = model.offer {
            EasierOfferToast(model: model, offer: offer)
                .padding(edge == .top ? .top : .bottom, atTheTop ? 82 : 26)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place)
                .transition(.move(edge: edge).combined(with: .opacity))
        } else if model.card == nil {
            StreakToast(model: model)
                .padding(edge == .top ? .top : .bottom, atTheTop ? 82 : 18)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place)
        }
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
                    .layoutPriority(1)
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
