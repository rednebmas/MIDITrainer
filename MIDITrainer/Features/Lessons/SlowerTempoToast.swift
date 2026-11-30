import SwiftUI

/// The toast at the bottom that offers a lower tempo when he keeps falling short: one tap takes it.
struct SlowerTempoToast: View {
    @ObservedObject var model: LessonPageModel
    let offer: SlowerTempoOffer

    var body: some View {
        HStack(spacing: 12) {
            Text(offer.message).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Button(action: model.acceptSlower) {
                Text("Try ♩ \(offer.slower)")
                    .font(LessonInk.rounded(16))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .background(GelFill(shape: Capsule(), isRaised: false))
            }
            Button(action: model.keepTempo) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 44, height: 44)
            }
            .buttonStyle(WellButtonStyle(radius: 22))
            .accessibilityLabel("Keep this tempo")
        }
        .buttonStyle(.plain)
        .foregroundStyle(LessonInk.ink)
        .padding(.leading, 20)
        .padding([.trailing, .vertical], 12)
        .frame(maxWidth: 540)
        .lessonGlass(in: Capsule())
    }
}
