import SwiftUI

struct CardsStageView: View {
    @ObservedObject var model: CardsModel
    @ObservedObject private var stage: CardsStage
    let deck: CardsDeck

    init(model: CardsModel, deck: CardsDeck) {
        self.model = model
        stage = model.stage
        self.deck = deck
    }

    var body: some View {
        CardsWebView(webView: stage.webView)
            .background { CardsBackground() }
            .navigationTitle(deck.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CardsStudyToolbar(stage: stage, deck: deck, course: model.crate.course(of: deck)) }
            .sheet(item: $stage.sheet) { CardsWebSheet(page: $0, deck: deck) }
            .sheet(isPresented: $stage.isComposing) {
                CardsComposerView(model: model, deck: deck) { stage.reload() }
            }
            .onAppear { stage.show(path: deck.studyPath) }
            .onDisappear { stage.park() }
    }
}
