import SwiftUI

/// The bars picked out to repeat: the rest of the page dimmed around them, from the moment a drag picks the first
/// one for as long as they repeat, and a repeat sign where they begin and where they end, the way music marks a
/// repeat. Nothing is drawn along the staves, because a box's edges read as more staff lines. The signs turn green
/// while a streak of clean passes is shown.
struct BarSelectionView: View {
    private static let dimming = 0.72
    static let fade = Animation.easeOut(duration: 0.25)

    @ObservedObject var model: LessonPageModel
    let layout: LessonPageLayout
    @State private var streak: CleanStreak.Mark?

    private var signColor: Color {
        streak != nil && streak?.bars == model.selection ? LessonInk.repeatSignDone : LessonInk.repeatSign
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let selection = model.selection, let section = model.selectedSection {
                spotlight(selection.spotlight(of: section, onPage: model.page, withTicks: model.showsTiming(section)))
                signs(of: selection, in: section)
            }
        }
        .allowsHitTesting(false)
        .animation(Self.fade, value: model.selection == nil)
        .animation(.easeInOut(duration: 0.3), value: streak)
        .showing(streakOf: model, in: $streak)
    }

    @ViewBuilder
    private func spotlight(_ windows: [LessonRect]) -> some View {
        if !windows.isEmpty {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: layout.pageSize))
                path.addRects(windows.map(layout.rect))
            }
            .fill(LessonInk.paper.opacity(Self.dimming), style: FillStyle(eoFill: true))
        }
    }

    @ViewBuilder
    private func signs(of selection: BarSelection, in section: LessonSection) -> some View {
        let bars = selection.bars(of: section)
        let lines = selection.rects(of: section, onPage: model.page).map(layout.rect)
        if let line = lines.first, let bar = bars.first, bar.page == model.page {
            sign(on: line, isStart: true, opensLine: section.opensItsLine(bar), of: section).path.fill(signColor)
        }
        if let line = lines.last, bars.last?.page == model.page {
            sign(on: line, isStart: false, of: section).path.fill(signColor)
        }
    }

    private func sign(on line: CGRect, isStart: Bool, opensLine: Bool = false, of section: LessonSection) -> RepeatSign {
        let staff = section.staffHeight * layout.pageSize.height
        return RepeatSign(line: line, isStart: isStart, opensLine: opensLine, staffHeight: staff, scale: layout.scale)
    }
}
