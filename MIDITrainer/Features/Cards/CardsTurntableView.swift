import SwiftUI

struct CardsTurntableView: View {
    @ObservedObject var model: CardsModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var allCardsDeck: CardsDeck?

    private var compact: Bool { sizeClass == .compact }
    private var sleeveWidth: CGFloat { compact ? 132 : 240 }

    var body: some View {
        if !model.crate.shelves.isEmpty {
            VStack(alignment: .leading, spacing: compact ? 16 : 18) {
                CardsHeading(title: "On the turntable")
                if let turntable = model.crate.turntable {
                    record(turntable)
                    buttons(for: turntable.deck)
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(.quaternary)
                        .frame(width: sleeveWidth, height: sleeveWidth)
                }
            }
            .animation(.snappy, value: model.crate.turntable?.deck)
            .sheet(item: $allCardsDeck) { CardsWebSheet(page: .list, deck: $0) }
        }
    }

    @ViewBuilder
    private func record(_ turntable: CardsTurntable) -> some View {
        let sleeve = CardsSleeveView(deck: turntable.deck, summary: turntable.summary, onTurntable: true)
            .frame(width: sleeveWidth)
            .padding(.trailing, sleeveWidth / 3)
            .accessibilityHidden(true)
        if compact {
            HStack(spacing: 16) {
                sleeve
                details(turntable)
            }
        } else {
            sleeve
            details(turntable)
        }
    }

    private func details(_ turntable: CardsTurntable) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(turntable.deck.name)
                .font((compact ? Font.title2 : .largeTitle).weight(.heavy))
                .lineLimit(3)
            Text(CardsCaption.course(turntable))
                .foregroundStyle(.secondary)
            if let pace = CardsCaption.pace(turntable.summary) {
                Text(pace)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .font(compact ? .subheadline : .callout)
        .accessibilityElement(children: .combine)
    }

    private func buttons(for deck: CardsDeck) -> some View {
        HStack(spacing: 12) {
            NavigationLink(value: deck) {
                Label("Play", systemImage: "play.fill")
            }
            .buttonStyle(CardsPillButtonStyle(prominent: true, height: compact ? 50 : 60))
            Button("All cards") { allCardsDeck = deck }
                .buttonStyle(CardsPillButtonStyle(prominent: false, height: compact ? 50 : 60))
        }
    }
}

private struct CardsPillButtonStyle: ButtonStyle {
    let prominent: Bool
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(prominent ? .title3.weight(.heavy) : .subheadline.weight(.semibold))
            .foregroundStyle(prominent ? Color(.systemBackground) : .primary)
            .padding(.horizontal, 22)
            .frame(maxWidth: prominent ? .infinity : nil, minHeight: height)
            .background { background }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }

    @ViewBuilder
    private var background: some View {
        if prominent {
            Capsule().fill(.primary)
        } else {
            Capsule()
                .fill(Color(.systemBackground).opacity(0.6))
                .overlay(Capsule().strokeBorder(Color(.systemGray), lineWidth: 2))
        }
    }
}
