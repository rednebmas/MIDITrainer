import SwiftUI

/// Sharp, in tune, and flat. After a miss the right one pulses and each plays its version.
struct TunervalAnswerButtons: View {
    @ObservedObject var model: TunervalModel

    var body: some View {
        VStack(spacing: 14) {
            button(.sharp, systemImage: "arrowtriangle.up.fill")
            button(.inTune, systemImage: "scope")
            button(.flat, systemImage: "arrowtriangle.down.fill")
        }
    }

    private func button(_ answer: TunervalAnswer, systemImage: String) -> some View {
        let missed = model.phase == .missed
        let isTarget = missed && model.question?.answer == answer
        return Button { model.answer(answer) } label: {
            Label(answer.displayName.capitalized, systemImage: systemImage)
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(.white.opacity(0.18), in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .opacity(missed && !isTarget ? 0.7 : 1)
        .modifier(Pulse(isActive: isTarget))
        .animation(.easeInOut(duration: 0.25), value: missed)
    }
}

private struct Pulse: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        if isActive {
            content.phaseAnimator([1.0, 1.08]) { $0.scaleEffect($1) } animation: { _ in .easeInOut(duration: 0.25) }
        } else {
            content
        }
    }
}

/// "Correct", or the original's "Incorrect / Answer: sharp" with a hint to compare.
struct TunervalStatusView: View {
    @ObservedObject var model: TunervalModel

    var body: some View {
        VStack(spacing: 6) {
            switch model.phase {
            case .correct:
                Text("Correct").font(.title2.weight(.semibold))
            case .missed:
                Text("Incorrect").font(.title2.weight(.semibold))
                Text("Answer: **\(model.question?.answer.displayName ?? "")**").font(.title3)
                Text("Tap a button to hear that version").font(.footnote).opacity(0.8)
            default:
                Text(" ").font(.title2)
            }
        }
        .multilineTextAlignment(.center)
        .frame(minHeight: 90)
    }
}

/// Replay while answering; Next after a miss.
struct TunervalPrimaryButton: View {
    @ObservedObject var model: TunervalModel

    var body: some View {
        Group {
            if model.phase == .missed {
                Button { model.next() } label: {
                    Text("Next")
                        .foregroundStyle(TunervalTheme.color(goalDays: model.goalDays))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(.white, in: .capsule)
                }
            } else {
                Button { model.replay() } label: {
                    Label("Replay", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(.white.opacity(0.18), in: .capsule)
                }
                .disabled(model.phase != .answering)
            }
        }
        .font(.title3.weight(.semibold))
        .buttonStyle(.plain)
    }
}
