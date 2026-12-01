import SwiftUI

/// A start timer beside a step with nothing to listen to, with its time under the button. It turns green at
/// the time the lesson suggests.
struct TimerStackView: View {
    @ObservedObject var model: LessonPageModel
    let timer: LessonTimer
    let layout: LessonPageLayout

    private var scale: CGFloat { layout.controlScale }
    private var isRunning: Bool { model.book.isRunning(timer.id) }

    private var anchors: [LessonAnchor] { model.lesson.anchors }
    private var pageTimers: [LessonAnchor] { model.timers(onPage: timer.anchor.page).map(\.anchor) }

    /// Timers on a page look alike: they share one size, and the suggested time shows under all of them or none.
    private var fit: Double { layout.fit(pageTimers, among: anchors) }
    private var showsSuggested: Bool { !pageTimers.contains { layout.isCrowded($0, among: anchors) } }

    var body: some View {
        TimelineView(.periodic(from: .now, by: isRunning ? 1 : 3600)) { moment in
            let seconds = model.book.seconds(on: timer.id, at: moment.date)
            let isReached = timer.suggestedSeconds.map { seconds >= Double($0) } ?? false
            MarginStack(anchor: timer.anchor, layout: layout, lesson: model.lesson, tight: .below(fit: fit)) { size in
                button(size: size, isReached: isReached)
            } details: { _ in
                clock(seconds, isReached: isReached)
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

    private func clock(_ seconds: Double, isReached: Bool) -> some View {
        VStack(spacing: 0) {
            Text(LessonTime.clock(seconds))
                .font(LessonInk.rounded(13 * scale))
                .foregroundStyle(isReached ? LessonInk.greenText : LessonInk.blueText)
            if let suggested = timer.suggestedSeconds, showsSuggested {
                Text("of \(LessonTime.clock(Double(suggested)))")
                    .font(LessonInk.rounded(11 * scale, .semibold))
                    .foregroundStyle(LessonInk.soft)
            }
        }
        .monospacedDigit()
        .fixedSize()
    }
}
