import SwiftUI

/// The bars picked out to repeat, marked the way music marks a repeat: a sign where they begin and a sign
/// where they end. Nothing is drawn along the staves, because a box's edges read as more staff lines.
struct BarSelectionView: View {
    @ObservedObject var model: LessonPageModel
    let layout: LessonPageLayout

    var body: some View {
        if let selection = model.selection, let section = model.selectedSection {
            let bars = selection.bars(of: section)
            let lines = selection.rects(of: section, onPage: model.page).map(layout.rect)
            if let line = lines.first, let bar = bars.first, bar.page == model.page {
                draw(sign(on: line, isStart: true, opensLine: section.opensItsLine(bar), of: section))
            }
            if let line = lines.last, bars.last?.page == model.page {
                draw(sign(on: line, isStart: false, of: section))
            }
        }
    }

    private func sign(on line: CGRect, isStart: Bool, opensLine: Bool = false, of section: LessonSection) -> RepeatSign {
        let staff = section.staffHeight * layout.pageSize.height
        return RepeatSign(line: line, isStart: isStart, opensLine: opensLine, staffHeight: staff, scale: layout.scale)
    }

    private func draw(_ sign: RepeatSign) -> some View {
        sign.path.fill(LessonInk.repeatSign).allowsHitTesting(false)
    }
}
