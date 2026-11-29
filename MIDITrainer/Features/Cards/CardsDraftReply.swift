import SwiftUI

struct CardsDraftReply: View {
    @ObservedObject var composer: CardsComposer

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let progress = composer.progress {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(progress).foregroundStyle(.secondary)
                }
            }
            if let draft = composer.draft { cards(of: draft) }
            if let message = composer.errorMessage { failure(message) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func cards(of draft: CardsDraft) -> some View {
        if draft.cards.isEmpty {
            Text("No cards came out of that. Try saying a bit more about what you want.")
                .foregroundStyle(.secondary)
        } else {
            CardsDraftHeader(draft: draft)
            VStack(spacing: 10) {
                ForEach(draft.cards.indices, id: \.self) { index in
                    CardsDraftCardRow(composer: composer, card: draft.cards[index], index: index)
                }
            }
            Text("Not right? Say what to change below.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message).foregroundStyle(.red)
            if composer.canRetry {
                Button("Try Again", action: composer.retry)
                    .buttonStyle(.bordered)
            }
        }
    }
}

struct CardsDraftHeader: View {
    let draft: CardsDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(draft.title.isEmpty ? "Your cards" : draft.title)
                .font(.title3.weight(.bold))
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        let count = draft.cards.count == 1 ? "1 card" : "\(draft.cards.count) cards"
        return [draft.artist, "Key \(draft.key)", count].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct CardsDraftCardRow: View {
    @ObservedObject var composer: CardsComposer
    let card: CardsDraftCard
    let index: Int

    private var isChosen: Bool { composer.chosen.contains(index) }

    var body: some View {
        Button { composer.toggle(index) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChosen ? Color.accentColor : .secondary)
                details
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(!card.problems.isEmpty)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(card.title)
                .font(.headline)
            if let section = card.section {
                Text(section)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text(content)
                .font(.callout.weight(.medium))
                .padding(.top, 2)
            ForEach(card.problems, id: \.self) { problem in
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private var content: String {
        if card.type == .chordMemory { return card.chords.joined(separator: "   ") }
        return [card.type.title, card.key.map { "key of \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }
}
