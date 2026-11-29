import SwiftUI

struct CardsComposerView: View {
    @ObservedObject var model: CardsModel
    @StateObject private var composer: CardsComposer
    private let onAdded: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(model: CardsModel, deck: CardsDeck?, onAdded: @escaping () -> Void) {
        self.model = model
        _composer = StateObject(wrappedValue: CardsComposer(deck: deck))
        self.onAdded = onAdded
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    CardsDestinationPicker(model: model, composer: composer)
                    if composer.messages.isEmpty { CardsComposerHints() }
                    ForEach(composer.messages) { CardsMessageBubble(message: $0) }
                    CardsDraftReply(composer: composer)
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            .background { CardsBackground() }
            .navigationTitle("Add Cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onDisappear { composer.cancel() }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            if composer.draft != nil { addButton }
            CardsComposerBar(composer: composer)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var addButton: some View {
        Button(action: add) {
            HStack {
                Text(addTitle)
                if composer.isSaving { ProgressView() }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .disabled(!composer.canAdd)
    }

    private var addTitle: String {
        let count = composer.chosenCards.count
        let cards = count == 1 ? "1 Card" : "\(count) Cards"
        return composer.deck.map { "Add \(cards) to \($0.name)" } ?? "Add \(cards)"
    }

    private func add() {
        Task {
            guard await composer.addChosen() else { return }
            onAdded()
            dismiss()
        }
    }
}

struct CardsComposerHints: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What should the cards be?")
                .font(.title3.weight(.bold))
            Text("Add a photo or screenshot of a song’s chords, paste a chord chart, or just say what you want, like “ii–V–I in all 12 keys with 7ths”.")
                .foregroundStyle(.secondary)
            Text("You’ll see the cards before anything is added.")
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }
}

struct CardsMessageBubble: View {
    let message: CardsComposer.Message

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if let photo = message.photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 180, maxHeight: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("Attached photo")
            }
            if !message.text.isEmpty {
                Text(message.text)
                    .lineLimit(8)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor.opacity(0.25), in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
