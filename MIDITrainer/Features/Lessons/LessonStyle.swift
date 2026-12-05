import PencilKit
import SwiftUI

/// The colors of the lessons design, as Sam approved them in the mockup, each with the value it takes in the
/// dark. In the dark the sheet is inverted: its paper is black and its ink white, and played notes stay green.
enum LessonInk {
    static let paperColor = dynamic("ffffff", "000000")
    static let paper = Color(paperColor)
    static let ink = Color(dynamic("1c1c1e", "f2f2f7"))
    static let soft = Color(dynamic("4a4a50", "aeaeb2"))
    static let faint = Color(dynamic("6e6e73", "8e8e93"))
    static let hairline = Color(dynamic("c7c7cc", "48484a"))
    static let blue = Color(hex: "2b7fee")
    static let deepBlue = Color(hex: "1a66d6")
    static let green = Color(hex: "25a35e")
    static let deepGreen = Color(hex: "178a4c")
    /// Blue and green as text on the page, lighter in the dark so they stay readable on black.
    static let blueText = Color(dynamic("1a66d6", "6ab0ff"))
    static let repeatSign = Color(dynamic("2b7fee", "4d9bff"))
    /// The repeat signs while a streak of clean passes is shown: the green of a played note.
    static let repeatSignDone = Color(playedNote)
    static let greenText = Color(dynamic("0e7a43", "4fd78a"))
    /// The mockup's softer text on the Lessons tab.
    static let softLabel = Color(UIColor { $0.userInterfaceStyle == .dark ? .secondaryLabel : UIColor(Color(hex: "4a4a50")) })
    static let well = Color(dynamic("787880", "787880", lightAlpha: 0.16, darkAlpha: 0.32))
    static let field = Color(dynamic("ffffff", "1c1c1e"))
    static let fieldEdge = Color(dynamic("8e8e93", "636366"))
    static let switchedOff = Color(dynamic("e9e9ee", "3a3a3c"))
    /// What a played note head turns. On white paper it is painted with a screen blend, which leaves the white
    /// alone; on the dark sheet with a multiply blend, which leaves the black alone.
    static let playedNote = dynamic("128749", "3ddc84")
    /// His timing under a note: violet when early and amber when late, pale for a little and strong at the
    /// edge of the window. Each shows as a small dot on white paper and on the black sheet.
    static let early = (slight: dynamic("a48cf0", "8f7ad6"), strong: dynamic("6a3de0", "b59bff"))
    static let late = (slight: dynamic("e8a13a", "c98a3a"), strong: dynamic("d2620a", "ffab3d"))
    /// The short line under a note that stands for the click, and the letter that names a row of them.
    static let tickMark = dynamic("4a4a50", "aeaeb2")
    /// The pill of time played over a page picture, with `paper` for its text.
    static let badge = Color(dynamic("1c1c1e", "f2f2f7", lightAlpha: 0.82, darkAlpha: 0.88))
    /// The card over a beat he has to have read already.
    static let cover = dynamic("dfe8f6", "232c3a")
    /// The soft light that follows his eyes (debug builds).
    static let gaze = Color(dynamic("8b5cf6", "b69cff"))
    /// A color he writes in with the Pencil. PencilKit is given the light value and makes its own dark one,
    /// so the dark value here is the one PencilKit makes. It turns a light color dark, so each is picked to
    /// show as a thin line on white and, as PencilKit turns it, on black.
    static func pencil(_ ink: LessonPencil.Ink) -> UIColor {
        let light = UIColor(Color(hex: onPaper(ink)))
        return UIColor { $0.userInterfaceStyle == .dark ? PKInkingTool.convertColor(light, from: .light, to: .dark) : light }
    }

    private static func onPaper(_ ink: LessonPencil.Ink) -> String {
        switch ink {
        case .pencil: "1c1c1e"
        case .red: "d42b20"
        case .orange: "d2620a"
        case .green: "228b3c"
        case .blue: "1a73e8"
        case .purple: "691fae"
        }
    }

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    private static func dynamic(_ light: String, _ dark: String, lightAlpha: Double = 1, darkAlpha: Double = 1) -> UIColor {
        UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            return UIColor(Color(hex: isDark ? dark : light)).withAlphaComponent(isDark ? darkAlpha : lightAlpha)
        }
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

/// A plain rounded button on a glass panel: the gray well of the mockup, or the "Done" in the ink's own color.
struct WellButtonStyle: ButtonStyle {
    var isDark = false
    var radius: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isDark ? LessonInk.paper : LessonInk.ink)
            .background(isDark ? LessonInk.ink : LessonInk.well, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension View {
    /// A picture of a page follows the sheet: white paper by day, inverted in the dark.
    func sheetColors() -> some View {
        modifier(SheetColors())
    }
}

private struct SheetColors: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if scheme == .dark { content.colorInvert() } else { content }
    }
}
