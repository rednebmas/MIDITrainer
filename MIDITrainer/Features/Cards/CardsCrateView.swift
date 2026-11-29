import SwiftUI

struct CardsCrateView: View {
    static let compactGutter: CGFloat = 20

    @ObservedObject var model: CardsModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var isComposing = false

    var body: some View {
        Group {
            if sizeClass == .compact { compact } else { regular }
        }
        .overlay { emptyState }
        .task { await model.loadCrateIfNeeded() }
        .toolbar { toolbar }
        .sheet(isPresented: $isComposing) {
            CardsComposerView(model: model, deck: model.crate.suggestedDestination) {
                Task { await model.loadCrate() }
            }
        }
        .navigationDestination(for: CardsDeck.self) { deck in
            CardsStageView(model: model, deck: deck)
                .onDisappear { Task { await model.refresh(deck) } }
        }
    }

    private var regular: some View {
        HStack(alignment: .top, spacing: 40) {
            VStack(alignment: .leading, spacing: 24) {
                CardsTurntableView(model: model)
                Spacer(minLength: 0)
                CardsLegend()
            }
            .frame(width: 320, alignment: .leading)
            .padding(.vertical, 24)
            ScrollView {
                shelves
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 24)
                    .padding(.trailing, 36)
            }
            .refreshable { await model.loadCrate() }
        }
        .padding(.leading, 28)
    }

    private var compact: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                CardsTurntableView(model: model)
                    .padding(.horizontal, Self.compactGutter)
                shelves
                CardsLegend()
                    .padding(.horizontal, Self.compactGutter)
            }
            .padding(.vertical, 16)
        }
        .refreshable { await model.loadCrate() }
    }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 36) {
            if let message = model.errorMessage {
                Text(message)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, sizeClass == .compact ? Self.compactGutter : 0)
            }
            ForEach(model.crate.shelves) { CardsShelfView(model: model, shelf: $0) }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.crate.shelves.isEmpty, model.errorMessage == nil {
            if model.crate.summariesLoaded {
                ContentUnavailableView("No decks yet", systemImage: "square.stack", description: Text("Tap + to make your first deck."))
            } else {
                ProgressView()
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.streak > 0 {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(model.streak) day streak")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Add Cards", systemImage: "plus") { isComposing = true }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Sign Out", role: .destructive) {
                    Task { await model.signOut() }
                }
            } label: {
                Label("Account", systemImage: "person.crop.circle")
            }
        }
    }
}
