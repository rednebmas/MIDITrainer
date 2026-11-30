import SwiftUI

/// Live wobble width: the bar shrinks as the note gets straighter.
struct StraightnessMeterView: View {
    @ObservedObject var model: SingModel

    private static let fullScaleCents = 60.0
    private static let straightCents = 15.0

    var body: some View {
        SingMeter(
            title: "Wobble",
            value: model.live.wobbleCents.map { "\(Int($0.rounded()))¢" } ?? "–",
            fraction: (model.live.wobbleCents ?? 0) / Self.fullScaleCents,
            color: (model.live.wobbleCents ?? 0) <= Self.straightCents ? .green : .orange,
            marker: Self.straightCents / Self.fullScaleCents
        )
        .animation(.easeOut(duration: 0.15), value: model.live.wobbleCents)
    }
}
