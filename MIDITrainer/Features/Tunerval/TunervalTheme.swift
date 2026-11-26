import SwiftUI

/// The original app's seven backgrounds; the color moves on each day the goal is met.
enum TunervalTheme {
    private static let colors: [UInt32] = [0xC04351, 0x6B1AA2, 0x008BB2, 0x283D3B, 0x574B90, 0x537780, 0x29A19C]

    static func color(goalDays: Int) -> Color {
        let hex = colors[goalDays % colors.count]
        return Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Double {
    var centsLabel: String {
        "±\(formatted(.number.precision(.fractionLength(1))))¢"
    }
}
