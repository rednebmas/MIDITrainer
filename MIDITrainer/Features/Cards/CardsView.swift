import SwiftUI

struct CardsView: View {
    @EnvironmentObject private var model: CardsModel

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
            .navigationTitle("Cards")
        }
        .task { await model.restoreSession() }
    }
}
