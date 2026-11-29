import SwiftUI

struct CardsStudyToolbar: ToolbarContent {
    @ObservedObject var stage: CardsStage
    let deck: CardsDeck
    let course: CardsCourse?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            CardsStudyTitle(stage: stage, deck: deck, course: course)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            CardsMetronomeButton(stage: stage)
            if sizeClass == .compact {
                Menu("Deck", systemImage: "ellipsis.circle") { deckTools }
            } else {
                deckTools
            }
        }
    }

    @ViewBuilder private var deckTools: some View {
        if course?.isEditable == true {
            Button("Add Cards", systemImage: "plus") { stage.isComposing = true }
        }
        ForEach(CardsDeckPage.allCases) { page in
            Button(page.title, systemImage: page.systemImage) { stage.sheet = page }
        }
        Button("Deck Settings", systemImage: "slider.horizontal.3") { stage.openDeckSettings() }
    }
}

struct CardsStudyTitle: View {
    @ObservedObject var stage: CardsStage
    let deck: CardsDeck
    let course: CardsCourse?

    var body: some View {
        HStack(spacing: 10) {
            CardsCoverView(deck: deck)
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(deck.name)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        [course?.name, "\(stage.played) played"].compactMap { $0 }.joined(separator: " · ")
    }
}

struct CardsMetronomeButton: View {
    @ObservedObject var stage: CardsStage

    var body: some View {
        Button { stage.toggleMetronome() } label: { label }
            .disabled(stage.metronome == nil)
            .accessibilityLabel("Metronome")
            .accessibilityValue(state)
    }

    @ViewBuilder private var label: some View {
        if let bpm = stage.metronome?.bpm {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                Text("\(bpm)")
                    .monospacedDigit()
            }
        } else {
            Label("Metronome", systemImage: symbol)
        }
    }

    private var isOn: Bool { stage.metronome?.isOn == true }

    private var symbol: String { isOn ? "metronome.fill" : "metronome" }

    private var state: String {
        let power = isOn ? "On" : "Off"
        return stage.metronome?.bpm.map { "\(power), \($0) BPM" } ?? power
    }
}
