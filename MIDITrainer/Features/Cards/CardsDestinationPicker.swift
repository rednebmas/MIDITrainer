import SwiftUI

struct CardsDestinationPicker: View {
    @ObservedObject var model: CardsModel
    @ObservedObject var composer: CardsComposer
    @State private var isNamingDeck = false

    var body: some View {
        Menu {
            ForEach(model.crate.editableShelves) { shelf in
                Picker(shelf.course.name, selection: $composer.deck) {
                    ForEach(shelf.decks) { Text($0.name).tag(Optional($0)) }
                }
                .pickerStyle(.inline)
            }
            Button("New Deck…", systemImage: "plus") { isNamingDeck = true }
        } label: {
            HStack {
                Text("Deck")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(composer.deck?.name ?? "Choose a deck")
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $isNamingDeck) {
            CardsNewDeckView(model: model, composer: composer)
        }
    }
}
