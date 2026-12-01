import SwiftUI

/// The page with everything that sits on it: the buttons in its margin, the bars on repeat, the tempo panel.
struct LessonSheetView: View {
    @ObservedObject var model: LessonPageModel
    let layout: LessonPageLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            LessonCanvas(model: model)
            sectionStacks { $0 != model.selection?.sectionId }
            ForEach(model.timers(onPage: model.page)) { timer in
                TimerStackView(model: model, timer: timer, layout: layout)
            }
            BarSelectionView(model: model, layout: layout)
            sectionStacks { $0 == model.selection?.sectionId }
            if let section = model.popover, section.anchor.page == model.page {
                TempoPopover(model: model, section: section)
                    .position(popoverCenter(for: section))
                    .transition(.opacity)
            }
        }
        .frame(width: layout.pageSize.width, height: layout.pageSize.height)
        .animation(.easeOut(duration: 0.15), value: model.popover?.id)
    }

    /// The buttons of the sections on this page whose ids pass `include`. Those of the bars on repeat go above
    /// the spotlight and every other button below it, so only theirs stays bright.
    private func sectionStacks(_ include: @escaping (String) -> Bool) -> some View {
        ForEach(model.sections(onPage: model.page).filter { include($0.id) }) { section in
            SectionStackView(model: model, section: section, layout: layout)
        }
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
