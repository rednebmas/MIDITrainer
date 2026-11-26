import SwiftUI

struct CardsCoverView: View {
    let deck: CardsDeck

    var body: some View {
        let design = CardsCoverDesign(deck: deck)
        Canvas { context, size in
            let scale = size.width / CardsCoverDesign.canvas
            context.scaleBy(x: scale, y: scale)
            CardsCoverPainter(design: design, context: context, showsTitle: size.width >= 64).paint()
        }
        .aspectRatio(1, contentMode: .fit)
        .background(design.palette.paper)
        .accessibilityHidden(true)
    }
}

private struct CardsCoverPainter {
    let design: CardsCoverDesign
    let context: GraphicsContext
    let showsTitle: Bool

    private var palette: CardsCoverPalette { design.palette }
    private static let keyInk = Color(hex: "1F2A26")

    func paint() {
        switch design.motif {
        case .staff: staff()
        case .keys: keys()
        case .blocks: blocks()
        case .interval: interval()
        case .typography: typography()
        }
    }

    private func staff() {
        for line in 0..<5 {
            let y = 22 + CGFloat(line) * 16
            stroke(Path { $0.addLines([CGPoint(x: 0, y: y), CGPoint(x: 160, y: y)]) }, palette.ink, width: 2.5)
        }
        let head = CGPoint(x: 70 + CGFloat(design.variation(1, below: 50)), y: 86 - CGFloat(design.variation(2, below: 9)) * 8)
        let stemsDown = head.y < 54
        let stemX = head.x + (stemsDown ? -12.5 : 12.5)
        let stem = Path { $0.addLines([CGPoint(x: stemX, y: head.y), CGPoint(x: stemX, y: head.y + (stemsDown ? 40 : -40))]) }
        stroke(stem, palette.accent, width: 3.5)
        noteHead(at: head, color: palette.accent)
        title(in: CGRect(x: 14, y: 100, width: 132, height: 48), maxSize: 26)
    }

    private func keys() {
        for key in 0..<7 {
            let rect = CGRect(x: 10 + CGFloat(key) * 20, y: -4, width: 20, height: 94)
            context.fill(Path(rect), with: .color(.white))
            context.stroke(Path(rect), with: .color(Self.keyInk), lineWidth: 2)
        }
        for key in [0, 1, 3, 4, 5] {
            context.fill(Path(CGRect(x: 24 + CGFloat(key) * 20, y: -4, width: 12, height: 52)), with: .color(Self.keyInk))
        }
        let root = design.variation(1, below: 3)
        for key in [root, root + 2, root + 4] {
            context.fill(circle(at: CGPoint(x: 20 + CGFloat(key) * 20, y: 74), radius: 6.5), with: .color(palette.mark))
        }
        title(in: CGRect(x: 12, y: 100, width: 136, height: 48), maxSize: 30)
    }

    private func blocks() {
        let twelveBar = [0, 0, 0, 0, 1, 1, 0, 0, 2, 1, 0, 2]
        let colors = [palette.accent, palette.ink, palette.pop]
        for (bar, chord) in twelveBar.enumerated() {
            let rect = CGRect(x: 15 + CGFloat(bar % 4) * 34, y: 14 + CGFloat(bar / 4) * 34, width: 28, height: 28)
            context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(colors[chord]))
        }
        title(in: CGRect(x: 15, y: 116, width: 130, height: 32), maxSize: 24)
    }

    private func interval() {
        let center = CGPoint(x: 80, y: 60)
        let radius: CGFloat = 40
        let dash = [2, 2 * .pi * radius / 12 - 2]
        context.stroke(circle(at: center, radius: radius), with: .color(palette.ink),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: dash))
        let first = design.variation(1, below: 12)
        let size = design.title.lowercased().contains("tritone") ? 6 : 1 + design.variation(2, below: 11)
        let from = point(onClock: first, center: center, radius: radius)
        let to = point(onClock: first + size, center: center, radius: radius)
        stroke(Path { $0.addLines([from, to]) }, palette.ink, width: 4)
        context.fill(circle(at: from, radius: 12), with: .color(palette.ink))
        context.fill(circle(at: to, radius: 12), with: .color(palette.accent))
        context.stroke(circle(at: to, radius: 12), with: .color(palette.ink), lineWidth: 3)
        title(in: CGRect(x: 14, y: 118, width: 132, height: 30), maxSize: 22)
    }

    private func typography() {
        context.fill(circle(at: CGPoint(x: 126, y: 30), radius: 58), with: .color(palette.accent))
        title(in: CGRect(x: 14, y: 36, width: 132, height: 112), maxSize: 64)
    }

    private func noteHead(at center: CGPoint, color: Color) {
        var head = context
        head.translateBy(x: center.x, y: center.y)
        head.rotate(by: .degrees(-20))
        head.fill(Path(ellipseIn: CGRect(x: -14, y: -10, width: 28, height: 20)), with: .color(color))
    }

    private func title(in box: CGRect, maxSize: CGFloat) {
        guard showsTitle else { return }
        let (text, size) = fittedTitle(in: box, maxSize: maxSize)
        let origin = CGPoint(x: box.minX, y: box.maxY - size.height)
        context.draw(text, in: CGRect(origin: origin, size: CGSize(width: box.width, height: size.height)))
    }

    private func fittedTitle(in box: CGRect, maxSize: CGFloat) -> (GraphicsContext.ResolvedText, CGSize) {
        var fontSize = maxSize
        while true {
            let text = context.resolve(styled(design.title, size: fontSize))
            let size = text.measure(in: CGSize(width: box.width, height: .greatestFiniteMagnitude))
            if fontSize <= 8 || (size.height <= box.height && widestWord(at: fontSize) <= box.width) {
                return (text, size)
            }
            fontSize -= 2
        }
    }

    private func widestWord(at fontSize: CGFloat) -> CGFloat {
        let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        return design.title.split(separator: " ").map {
            context.resolve(styled(String($0), size: fontSize)).measure(in: unbounded).width
        }.max() ?? 0
    }

    private func styled(_ string: String, size: CGFloat) -> Text {
        Text(string)
            .font(.system(size: size, weight: .heavy).leading(.tight))
            .tracking(-size * 0.02)
            .foregroundStyle(palette.ink)
    }

    private func stroke(_ path: Path, _ color: Color, width: CGFloat) {
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func circle(at center: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func point(onClock hour: Int, center: CGPoint, radius: CGFloat) -> CGPoint {
        let angle = (Double(hour % 12) / 12 - 0.25) * 2 * .pi
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }
}
