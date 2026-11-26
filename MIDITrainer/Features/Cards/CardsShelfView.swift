import SwiftUI

struct CardsShelfView: View {
    @ObservedObject var model: CardsModel
    let shelf: CardsShelf
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardsHeading(title: shelf.course.name)
                .padding(.horizontal, sizeClass == .compact ? CardsCrateView.compactGutter : 0)
            if sizeClass == .compact { row } else { grid }
        }
    }

    private var grid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 140, maximum: 170), spacing: 32, alignment: .top)],
            alignment: .leading,
            spacing: 32
        ) {
            ForEach(shelf.decks) { CardsSleeveTile(model: model, deck: $0) }
        }
    }

    private var row: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 32) {
                ForEach(shelf.decks) { CardsSleeveTile(model: model, deck: $0).frame(width: 140) }
            }
            .padding(.horizontal, CardsCrateView.compactGutter)
            .padding(.vertical, 12)
        }
    }
}

struct CardsSleeveTile: View {
    @ObservedObject var model: CardsModel
    let deck: CardsDeck

    private var summary: CardsDeckSummary? { model.crate.summaries[deck.id] }

    var body: some View {
        NavigationLink(value: deck) {
            VStack(alignment: .leading, spacing: 14) {
                CardsSleeveView(deck: deck, summary: summary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(deck.name)
                        .font(.headline.weight(.bold))
                        .lineLimit(2)
                    Text(CardsCaption.shelf(deck, summary))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(CardsCaption.spoken(deck, summary))
    }
}

struct CardsHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .tracking(1)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

struct CardsLegend: View {
    var body: some View {
        Text("Out of the sleeve: played today. Sticker: cards you haven’t played yet.")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
