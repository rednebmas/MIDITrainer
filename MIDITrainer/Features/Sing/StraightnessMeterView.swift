import SwiftUI

/// Live wobble width: the bar shrinks as the note gets straighter.
struct StraightnessMeterView: View {
    @ObservedObject var model: SingModel

    private static let fullScaleCents = 60.0
    private static let straightCents = 15.0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Wobble")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(model.live.wobbleCents.map { "\(Int($0.rounded()))¢" } ?? "–")
                    .font(.title3.monospacedDigit().weight(.semibold))
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(fillColor)
                        .frame(width: geometry.size.width * fillFraction)
                    Rectangle()
                        .fill(.primary.opacity(0.6))
                        .frame(width: 2)
                        .offset(x: geometry.size.width * Self.straightCents / Self.fullScaleCents)
                }
            }
            .frame(height: 14)
            .animation(.easeOut(duration: 0.15), value: model.live.wobbleCents)
        }
        .accessibilityElement(children: .combine)
    }

    private var fillFraction: CGFloat {
        min((model.live.wobbleCents ?? 0) / Self.fullScaleCents, 1)
    }

    private var fillColor: Color {
        (model.live.wobbleCents ?? 0) <= Self.straightCents ? .green : .orange
    }
}
