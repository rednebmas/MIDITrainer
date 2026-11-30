import SwiftUI

extension Color {
    static let singPage = Color(.systemGroupedBackground)
    static let singSurface = Color(.secondarySystemGroupedBackground)
}

extension View {
    func singPill(fill: Color = .singSurface) -> some View {
        font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(fill, in: .capsule)
    }
}

/// A titled card on the Sing screen.
struct SingCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.singSurface, in: .rect(cornerRadius: 24, style: .continuous))
    }
}

/// A labeled bar for a live reading. The marker, if any, sits at a fixed fraction of the track.
struct SingMeter: View {
    let title: String
    let value: String
    let fraction: Double
    let color: Color
    var marker: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold).monospacedDigit())
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(color)
                        .frame(width: geometry.size.width * min(max(fraction, 0), 1))
                    if let marker {
                        Rectangle()
                            .fill(.primary.opacity(0.6))
                            .frame(width: 2)
                            .offset(x: geometry.size.width * marker)
                    }
                }
                .clipShape(.capsule)
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}
