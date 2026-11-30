import SwiftUI

/// A start timer beside a step with nothing to listen to. It turns green at the time the lesson suggests.
struct TimerStackView: View {
    @ObservedObject var model: LessonPageModel
    let timer: LessonTimer
    let layout: LessonPageLayout

    private var scale: CGFloat { layout.controlScale }
    private var isRunning: Bool { model.book.isRunning(timer.id) }
    private var isCompact: Bool {
        layout.isCrowded(timer.anchor, among: model.lesson.sections.map(\.anchor) + model.lesson.timers.map(\.anchor))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: isRunning ? 1 : 3600)) { moment in
            stack(seconds: model.book.seconds(on: timer.id, at: moment.date))
        }
    }

    @ViewBuilder
    private func stack(seconds: Double) -> some View {
        let anchor = layout.point(timer.anchor)
        let isReached = timer.suggestedSeconds.map { seconds >= Double($0) } ?? false
        if isCompact {
            HStack(spacing: 3 * scale) {
                button(size: 20, isReached: isReached)
                clock(seconds, isReached: isReached, sizes: (10.5, 8.5), alignment: .leading)
            }
            .frame(width: max(anchor.x - 4 * scale, 40), alignment: .trailing)
            .position(x: max(anchor.x - 4 * scale, 40) / 2, y: anchor.y)
        } else {
            VStack(spacing: scale) {
                button(size: 30, isReached: isReached).frame(width: 44 * scale, height: 36 * scale)
                clock(seconds, isReached: isReached, sizes: (13, 11), alignment: .center)
            }
            .position(x: layout.marginX, y: anchor.y + 16 * scale)
        }
    }

    private func button(size: CGFloat, isReached: Bool) -> some View {
        Button { model.book.toggleTimer(timer) } label: {
            GelDisc(
                symbol: isRunning ? "pause.fill" : "stopwatch", tint: isReached ? .green : .blue,
                size: size * scale, symbolSize: size * scale * (isRunning ? 0.36 : 0.5)
            )
            .frame(minWidth: 30, minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((isRunning ? "Pause the " : "Start the ") + timer.name + " timer")
    }

    private func clock(_ seconds: Double, isReached: Bool, sizes: (CGFloat, CGFloat), alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(LessonTime.clock(seconds))
                .font(LessonInk.rounded(sizes.0 * scale))
                .foregroundStyle(isReached ? LessonInk.greenText : LessonInk.deepBlue)
            if let suggested = timer.suggestedSeconds {
                Text("of \(LessonTime.clock(Double(suggested)))")
                    .font(LessonInk.rounded(sizes.1 * scale, .semibold))
                    .foregroundStyle(LessonInk.soft)
            }
        }
        .monospacedDigit()
        .fixedSize()
    }
}
