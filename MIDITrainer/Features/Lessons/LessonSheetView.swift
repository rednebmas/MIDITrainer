import SwiftUI

/// The page with everything that sits on it: the buttons in its margin, the bars on repeat, the tempo panel.
struct LessonSheetView: View {
    @ObservedObject var model: LessonPageModel
    let layout: LessonPageLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            LessonCanvas(model: model)
            BarSelectionView(model: model, layout: layout)
            ForEach(model.sections(onPage: model.page)) { section in
                SectionStackView(model: model, section: section, layout: layout)
            }
            ForEach(model.timers(onPage: model.page)) { timer in
                TimerStackView(model: model, timer: timer, layout: layout)
            }
            if let section = model.popover, section.anchor.page == model.page {
                TempoPopover(model: model, section: section)
                    .position(popoverCenter(for: section))
                    .transition(.opacity)
            }
        }
        .frame(width: layout.pageSize.width, height: layout.pageSize.height)
        .animation(.easeOut(duration: 0.15), value: model.popover?.id)
    }

    /// Beside the section's button, pulled up or in when it would leave the page.
    private func popoverCenter(for section: LessonSection) -> CGPoint {
        let size = TempoPopover.size(for: section)
        let anchor = layout.point(section.anchor)
        let left = min(64 * layout.controlScale, layout.pageSize.width - size.width - 8)
        let top = min(max(anchor.y - 34 * layout.controlScale, 8), layout.pageSize.height - size.height - 12)
        return CGPoint(x: left + size.width / 2, y: top + size.height / 2)
    }
}
