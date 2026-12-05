import SwiftUI

/// The page with everything that sits on it: the buttons in its margin, the bars on repeat, the tempo panel.
struct LessonSheetView: View {
    /// What lies over what. The bars on repeat dim everything under their spotlight, so the button of their
    /// section goes above it and every other section's stays below: only theirs stays bright.
    private enum Layer {
        static let spotlight = 1.0
        static let lit = 2.0
        static let panel = 3.0
    }

    @ObservedObject var model: LessonPageModel
    let layout: LessonPageLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            LessonCanvas(model: model)
            ForEach(model.timers(onPage: model.page)) { timer in
                TimerStackView(model: model, timer: timer, layout: layout)
            }
            BarSelectionView(model: model, layout: layout).zIndex(Layer.spotlight)
            Group {
                sectionStacks
                tempoPanel
            }
            .animation(.easeInOut(duration: 0.3), value: model.selection)
        }
        .frame(width: layout.pageSize.width, height: layout.pageSize.height)
        .gazeSheet(model)
        .animation(.easeOut(duration: 0.15), value: model.popover?.id)
    }

    /// A section's button glides to its bars on repeat and back, so it keeps one identity whichever layer it
    /// is on. Only another section's bars on repeat put it under the dimming: with none it is above, so the
    /// button of bars just let go stays bright while the dimming fades.
    private var sectionStacks: some View {
        ForEach(model.sections(onPage: model.page)) { section in
            let isDimmed = model.selection.map { $0.sectionId != section.id } ?? false
            SectionStackView(model: model, section: section, layout: layout)
                .zIndex(isDimmed ? 0 : Layer.lit)
        }
    }

    @ViewBuilder
    private var tempoPanel: some View {
        if let section = model.popover, anchor(of: section).page == model.page {
            TempoPopover(model: model, section: section)
                .position(popoverCenter(for: section))
                .transition(.opacity)
                .zIndex(Layer.panel)
        }
    }

    private func anchor(of section: LessonSection) -> LessonAnchor {
        model.anchor(of: section, onPage: model.page)
    }

    /// Beside the section's button, pulled up or in when it would leave the page.
    private func popoverCenter(for section: LessonSection) -> CGPoint {
        let size = TempoPopover.size(for: section)
        let button = layout.point(anchor(of: section))
        let left = min(64 * layout.controlScale, layout.pageSize.width - size.width - 8)
        let top = min(max(button.y - 34 * layout.controlScale, 8), layout.pageSize.height - size.height - 12)
        return CGPoint(x: left + size.width / 2, y: top + size.height / 2)
    }
}
