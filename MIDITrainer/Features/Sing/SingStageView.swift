import SwiftUI

/// The live readings in one card: the scrolling pitch graph over the hold and wobble meters.
struct SingStageView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        VStack(spacing: 0) {
            SingPitchGraphView(model: model)
            Divider()
            HStack(spacing: 24) {
                SingHoldView(model: model)
                StraightnessMeterView(model: model)
            }
            .padding(16)
            .opacity(model.phase == .sing ? 1 : 0.4)
        }
        .background(Color.singSurface)
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }
}
