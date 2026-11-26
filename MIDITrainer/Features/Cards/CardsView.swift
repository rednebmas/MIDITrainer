import SwiftUI

struct CardsView: View {
    @StateObject private var model: CardsModel

    init(midiService: MIDIService) {
        _model = StateObject(wrappedValue: CardsModel(midiService: midiService))
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.session {
                case .checking: ProgressView()
                case .signedOut: CardsLoginView(model: model)
                case .signedIn: CardsCrateView(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { CardsBackground() }
            .navigationTitle("Cards")
        }
        .task { await model.restoreSession() }
    }
}
