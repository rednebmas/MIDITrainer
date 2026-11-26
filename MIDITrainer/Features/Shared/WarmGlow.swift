import SwiftUI

struct WarmGlow: View {
    let opacity: Double

    var body: some View {
        RadialGradient(
            colors: [Color(red: 1.0, green: 0.75, blue: 0.3).opacity(opacity), .clear],
            center: UnitPoint(x: 0.5, y: 0.4),
            startRadius: 80,
            endRadius: 600
        )
        .allowsHitTesting(false)
    }
}
