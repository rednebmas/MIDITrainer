import SwiftUI

/// A start timer beside a step with nothing to listen to. It turns green at the time the lesson suggests.
struct TimerStackView: View {
    @ObservedObject var model: LessonPageModel
    let timer: LessonTimer
    let layout: LessonPageLayout

    private var scale: CGFloat { layout.controlScale }
    private var isRunning: Bool { model.book.isRunning(timer.id) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: isRunning ? 1 : 3600)) { moment in
            let seconds = model.book.seconds(on: timer.id, at: moment.date)
            let isReached = timer.suggestedSeconds.map { seconds >= Double($0) } ?? false
            MarginStack(anchor: timer.anchor, layout: layout, lesson: model.lesson) { size in
                button(size: size, isReached: isReached)
            } details: { isCompact in
                clock(seconds, isReached: isReached, isCompact: isCompact)
            }
        }
    }

    private func button(size: CGFloat, isReached: Bool) -> some View {
        Button { model.book.toggleTimer(timer) } label: {
            GelDisc(
                symbol: isRunning ? "pause.fill" : "stopwatch", tint: isReached ? .green : .blue,
                size: size, symbolSize: size * (isRunning ? 0.36 : 0.5)
            )
            .frame(minWidth: 30, minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((isRunning ? "Pause the " : "Start the ") + timer.name + " timer")
    }

    private func clock(_ seconds: Double, isReached: Bool, isCompact: Bool) -> some View {
        VStack(alignment: isCompact ? .leading : .center, spacing: 0) {
            Text(LessonTime.clock(seconds))
                .font(LessonInk.rounded((isCompact ? 10.5 : 13) * scale))
                .foregroundStyle(isReached ? LessonInk.greenText : LessonInk.blueText)
            if let suggested = timer.suggestedSeconds {
                Text("of \(LessonTime.clock(Double(suggested)))")
                    .font(LessonInk.rounded((isCompact ? 8.5 : 11) * scale, .semibold))
                    .foregroundStyle(LessonInk.soft)
            }
        }
        .monospacedDigit()
        .fixedSize()
    }
}
