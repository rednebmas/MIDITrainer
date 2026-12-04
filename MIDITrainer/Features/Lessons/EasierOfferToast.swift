import SwiftUI

/// The toast at the bottom that offers an easier way when he keeps falling short: one tap takes it, or, for
/// one hand alone, it only says so.
struct EasierOfferToast: View {
    @ObservedObject var model: LessonPageModel
    let offer: EasierOffer

    var body: some View {
        HStack(spacing: 12) {
            Text(offer.message).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            way
            Button(action: model.keepTempo) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 44, height: 44)
            }
            .buttonStyle(WellButtonStyle(radius: 22))
            .accessibilityLabel("Not now")
        }
        .buttonStyle(.plain)
        .foregroundStyle(LessonInk.ink)
        .padding(.leading, 20)
        .padding([.trailing, .vertical], 12)
        .frame(maxWidth: 540)
        .lessonGlass(in: Capsule())
    }

    @ViewBuilder private var way: some View {
        switch offer.way {
        case .clickTheOne: take("Click the One")
        case .slower(let tempo): take("Try ♩ \(tempo)")
        case .oneHand:
            Text("Try one hand alone").font(LessonInk.rounded(16)).foregroundStyle(LessonInk.soft).lineLimit(1)
        }
    }

    private func take(_ title: String) -> some View {
        Button(action: model.takeOffer) {
            Text(title)
                .font(LessonInk.rounded(16))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 44)
                .background(GelFill(shape: Capsule(), isRaised: false))
        }
    }
}
