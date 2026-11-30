import SwiftUI

/// The colors of the lessons design, as Sam approved them in the mockup.
enum LessonInk {
    static let ink = Color(hex: "1c1c1e")
    static let soft = Color(hex: "4a4a50")
    static let faint = Color(hex: "6e6e73")
    static let hairline = Color(hex: "c7c7cc")
    static let blue = Color(hex: "2b7fee")
    static let deepBlue = Color(hex: "1a66d6")
    static let green = Color(hex: "25a35e")
    static let deepGreen = Color(hex: "178a4c")
    static let greenText = Color(hex: "0e7a43")
    /// The mockup's softer text on the Lessons tab, which follows the system's light and dark.
    static let softLabel = Color(UIColor { $0.userInterfaceStyle == .dark ? .secondaryLabel : UIColor(red: 0x4a / 255, green: 0x4a / 255, blue: 0x50 / 255, alpha: 1) })
    static let well = Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255).opacity(0.16)
    /// What a played note head turns, painted with a screen blend so the white of the page is left alone.
    static let playedNote = UIColor(red: 0.07, green: 0.53, blue: 0.30, alpha: 1)

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// The raised blue (or green) fill of every lesson button: a slight gradient, a faint white edge, a centered shadow.
struct GelFill<S: InsettableShape>: View {
    enum Tint {
        case blue
        case green

        var colors: [Color] {
            switch self {
            case .blue: [Color(hex: "6ab0ff"), LessonInk.blue, LessonInk.deepBlue]
            case .green: [Color(hex: "7bdca0"), LessonInk.green, LessonInk.deepGreen]
            }
        }

        var shadow: Color {
            switch self {
            case .blue: Color(red: 10 / 255, green: 40 / 255, blue: 100 / 255).opacity(0.5)
            case .green: Color(red: 8 / 255, green: 60 / 255, blue: 30 / 255).opacity(0.5)
            }
        }
    }

    let shape: S
    var tint = Tint.blue
    var isRaised = true

    var body: some View {
        shape
            .fill(LinearGradient(stops: [
                .init(color: tint.colors[0], location: 0), .init(color: tint.colors[1], location: 0.55),
                .init(color: tint.colors[2], location: 1)
            ], startPoint: .top, endPoint: .bottom))
            .overlay(shape.stroke(Color.white.opacity(0.5), lineWidth: 1).offset(y: 1).mask(shape))
            .overlay(shape.strokeBorder(Color.white.opacity(0.38), lineWidth: 1))
            .shadow(color: isRaised ? tint.shadow : .clear, radius: 1.5)
    }
}

/// A round gel button face with a symbol on it.
struct GelDisc: View {
    let symbol: String
    var tint = GelFill<Circle>.Tint.blue
    var size: CGFloat = 30
    var symbolSize: CGFloat = 12
    var isRaised = true

    var body: some View {
        GelFill(shape: Circle(), tint: tint, isRaised: isRaised)
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol).font(.system(size: symbolSize, weight: .black)).foregroundStyle(.white))
    }
}

extension View {
    /// The system's Liquid Glass, with a plain material standing in before iOS 26.
    @ViewBuilder
    func lessonGlass(in shape: some Shape) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.75), lineWidth: 1))
                .shadow(color: .black.opacity(0.16), radius: 15, y: 10)
        }
    }
}

/// A plain rounded button on a glass panel: the gray well of the mockup, or the dark "Done".
struct WellButtonStyle: ButtonStyle {
    var isDark = false
    var radius: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isDark ? Color.white : LessonInk.ink)
            .background(isDark ? LessonInk.ink : LessonInk.well, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
