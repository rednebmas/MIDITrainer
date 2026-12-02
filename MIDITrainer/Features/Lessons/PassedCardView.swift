import SwiftUI

/// The small card that drops in when a section is passed, with his numbers.
struct PassedCardView: View {
    @ObservedObject var model: LessonPageModel
    let card: LessonPageModel.PassedCard

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                GelDisc(symbol: "checkmark", tint: .green, size: 36, symbolSize: 16, isRaised: false)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(card.section.name) passed").font(.system(size: 19, weight: .bold)).lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail).font(.system(size: 14)).foregroundStyle(LessonInk.soft).lineLimit(1)
                    }
                }
                Spacer(minLength: 12)
                Button(action: model.closeCard) {
                    Text("Done").font(.system(size: 15, weight: .semibold)).padding(.horizontal, 16).frame(height: 40)
                }
                .buttonStyle(WellButtonStyle(radius: 20))
            }
            HStack(spacing: 10) {
                tile("\(card.passes)", card.passes == 1 ? "clean pass" : "clean passes")
                tile("♩ \(card.tempo)", "tempo")
                if let typical = card.typicalMs {
                    tile("\(Int(typical.rounded())) ms", "from the click")
                }
                tile(LessonTime.clock(card.seconds), "on this section")
            }
        }
        .foregroundStyle(LessonInk.ink)
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: 520)
        .lessonGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// Under the title: the voicing where there was a choice, how many beats were covered where he reads ahead, and
    /// what comes next.
    private var detail: String {
        [card.voicing, CoveredBeats.label(card.covered).map { "With \($0)" }, card.next.map { "Next: \($0.name)" }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func tile(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(LessonInk.rounded(22)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
            Text(caption).font(.system(size: 12)).foregroundStyle(LessonInk.soft).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(LessonInk.well.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
