import SwiftUI

struct DynamicBackgroundView: View {
    @ObservedObject var model: PracticeModel

    var body: some View {
        WarmGlow(opacity: warmthOpacity)
            .animation(.easeInOut(duration: 0.8), value: model.currentStreak)
    }

    private var warmthOpacity: Double {
        switch model.currentStreak {
        case 0: return 0
        case 1...2: return 0.10
        case 3...5: return 0.20
        case 6...9: return 0.35
        default: return 0.50
        }
    }
}
