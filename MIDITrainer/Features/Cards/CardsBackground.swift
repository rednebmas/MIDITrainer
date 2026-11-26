import SwiftUI

struct CardsBackground: View {
    var body: some View {
        WarmGlow(opacity: 0.2)
            .background(Color(.systemBackground))
            .ignoresSafeArea()
    }
}
