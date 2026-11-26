import SwiftUI

/// The interval being asked, its current difficulty, and its best.
struct TunervalIntervalHeader: View {
    @ObservedObject var model: TunervalModel
    @State private var bestPop = 1.0

    var body: some View {
        VStack(spacing: 10) {
            Text(direction)
                .font(.title3.weight(.medium))
                .opacity(0.85)
            Text(name)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .contentTransition(.opacity)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            HStack(spacing: 28) {
                label("now", cents: model.currentScore?.cents)
                label("best", cents: model.currentScore?.bestCents)
                    .scaleEffect(bestPop)
            }
        }
        .animation(.spring(duration: 0.4), value: model.question?.interval)
        .onChange(of: model.currentScore?.bestCents) { old, new in
            guard let old, let new, new < old else { return }
            bestPop = 1.6
            withAnimation(.spring(duration: 0.5, bounce: 0.5)) { bestPop = 1 }
        }
    }

    private var direction: String {
        model.question.map { IntervalName.direction(semitones: $0.interval) } ?? " "
    }

    private var name: String {
        guard let interval = model.question?.interval else { return " " }
        return IntervalName.title(semitones: interval)
    }

    private func label(_ title: String, cents: Double?) -> some View {
        VStack(spacing: 2) {
            Text(cents?.centsLabel ?? " ")
                .font(.title2.monospacedDigit().weight(.semibold))
                .contentTransition(.numericText(value: cents ?? 0))
                .animation(.default, value: cents)
            Text(title)
                .font(.caption.weight(.medium))
                .textCase(.uppercase)
                .opacity(0.7)
        }
    }
}
