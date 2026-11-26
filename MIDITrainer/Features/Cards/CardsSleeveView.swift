import SwiftUI

struct CardsSleeveView: View {
    let deck: CardsDeck
    let summary: CardsDeckSummary?
    var onTurntable = false

    static let shadow = Color(red: 60 / 255, green: 40 / 255, blue: 10 / 255)

    private var recordPeek: CGFloat {
        if onTurntable { return 1 / 3 }
        return summary?.playedToday == true ? 0.175 : 0
    }

    private var newCards: Int { onTurntable ? 0 : summary?.newCards ?? 0 }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .topLeading) {
                CardsRecordView(label: CardsCoverDesign(deck: deck).palette.accent)
                    .frame(width: width * 0.9, height: width * 0.9)
                    .offset(x: width * (0.1 + recordPeek), y: width * 0.05)
                cover
                if newCards > 0 {
                    CardsStickerView(count: newCards, scale: width / CardsCoverDesign.canvas)
                        .offset(x: -width * 0.06, y: -width * 0.06)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.spring(duration: 0.6), value: recordPeek)
    }

    private var cover: some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return CardsCoverView(deck: deck)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.black.opacity(0.08)))
            .shadow(color: Self.shadow.opacity(0.22), radius: 9, y: 10)
            .shadow(color: Self.shadow.opacity(0.16), radius: 1.5, y: 2)
    }
}

struct CardsRecordView: View {
    let label: Color

    private static let vinyl = Color(hex: "16161A")
    private static let groove = Color(hex: "3A3A40")

    var body: some View {
        Canvas { context, size in
            let diameter = min(size.width, size.height)
            func disc(_ fraction: CGFloat) -> Path {
                let side = diameter * fraction
                return Path(ellipseIn: CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side))
            }
            context.fill(disc(1), with: .color(Self.vinyl))
            context.stroke(disc(0.99), with: .color(.white.opacity(0.3)), lineWidth: 1.5)
            for fraction in [0.86, 0.72, 0.58, 0.44] {
                context.stroke(disc(fraction), with: .color(Self.groove), lineWidth: 1)
            }
            context.fill(disc(0.32), with: .color(label))
            context.fill(disc(0.055), with: .color(Self.vinyl))
        }
        .shadow(color: CardsSleeveView.shadow.opacity(0.25), radius: 5, y: 6)
        .accessibilityHidden(true)
    }
}

private struct CardsStickerView: View {
    let count: Int
    let scale: CGFloat

    var body: some View {
        Text("\(count) new")
            .font(.system(size: 17 * scale, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 14 * scale)
            .frame(height: 44 * scale)
            .background(Capsule().fill(Color(hex: "1C1C1E")))
            .shadow(color: CardsSleeveView.shadow.opacity(0.3), radius: 3 * scale, y: 3 * scale)
            .fixedSize()
            .rotationEffect(.degrees(-8))
    }
}
