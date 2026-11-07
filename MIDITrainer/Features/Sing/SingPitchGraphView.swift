import SwiftUI

/// Scrolls the sung pitch past the target. Line, zone and grid all derive from the one
/// timeline date, so everything moves rigidly. In Harmony a faint line marks the root at its
/// true distance from the target.
struct SingPitchGraphView: View {
    static let keysColor = Color.blue

    @ObservedObject var model: SingModel

    private static let visibleSeconds = 5.0
    private static let displayDelay = 0.15
    private static let lineWidth = 4.0

    var body: some View {
        TimelineView(.animation(paused: !model.isRunning)) { timeline in
            Canvas { context, size in
                drawZone(in: &context, size: size)
                drawLine(in: &context, size: size, now: timeline.date)
            }
        }
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel("Live pitch against the target note")
    }

    private var target: Int? { model.prompt?.target }
    private var geometry: SingGraphGeometry { SingGraphGeometry(prompt: model.prompt) }

    private func y(cents: Double, size: CGSize) -> CGFloat {
        size.height * geometry.fraction(cents: cents)
    }

    private func zoneRect(size: CGSize) -> CGRect {
        let top = y(cents: SungNoteGrade.zoneCents, size: size)
        return CGRect(x: 0, y: top, width: size.width, height: y(cents: -SungNoteGrade.zoneCents, size: size) - top)
    }

    private func drawZone(in context: inout GraphicsContext, size: CGSize) {
        context.fill(Path(zoneRect(size: size)), with: .color(.green.opacity(0.25)))
        let centerY = y(cents: 0, size: size)
        var center = Path()
        center.move(to: CGPoint(x: 0, y: centerY))
        center.addLine(to: CGPoint(x: size.width, y: centerY))
        context.stroke(center, with: .color(.green.opacity(0.7)), lineWidth: 1)
        if let target {
            let name = model.prompt?.harmony == nil ? NoteName.label(midiNote: target) : "target"
            let label = Text(name).font(.headline).foregroundStyle(.green)
            context.draw(label, at: CGPoint(x: 12, y: centerY - 4), anchor: .bottomLeading)
        }
        if let rootCents = geometry.rootCents { drawRoot(at: rootCents, in: &context, size: size) }
    }

    private func drawRoot(at cents: Double, in context: inout GraphicsContext, size: CGSize) {
        let rootY = y(cents: cents, size: size)
        var line = Path()
        line.move(to: CGPoint(x: 0, y: rootY))
        line.addLine(to: CGPoint(x: size.width, y: rootY))
        context.stroke(line, with: .color(.secondary.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
        let label = Text("root").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
        context.draw(label, at: CGPoint(x: size.width - 12, y: rootY - 4), anchor: .bottomTrailing)
    }

    private func drawLine(in context: inout GraphicsContext, size: CGSize, now: Date) {
        guard let target, let anchor = model.trace.anchor else { return }
        let pointsPerSecond = size.width / Self.visibleSeconds
        let runs = SingGraphGeometry.segments(model.trace.frames, target: target)
        let keyRuns = SingGraphGeometry.keySegments(model.trace.keys, target: target)
        let path = linePath(runs, pointsPerSecond: pointsPerSecond, size: size)
        let elapsed = now.timeIntervalSince(anchor) - Self.displayDelay
        let scroll = CGAffineTransform(translationX: size.width - elapsed * pointsPerSecond, y: 0)
        let scrolled = path.applying(scroll)
        let style = StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round)
        if !keyRuns.isEmpty {
            let keys = linePath(keyRuns, pointsPerSecond: pointsPerSecond, size: size).applying(scroll)
            context.stroke(keys, with: .color(Self.keysColor.opacity(0.55)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            drawKeysLegend(in: &context)
        }
        context.stroke(scrolled, with: .color(.orange), style: style)
        context.clip(to: Path(zoneRect(size: size)))
        context.stroke(scrolled, with: .color(.green), style: style)
    }

    private func linePath(_ runs: [[(time: TimeInterval, cents: Double)]], pointsPerSecond: CGFloat, size: CGSize) -> Path {
        var path = Path()
        for run in runs {
            path.addLines(run.map { CGPoint(x: $0.time * pointsPerSecond, y: y(cents: $0.cents, size: size)) })
        }
        return path
    }

    private func drawKeysLegend(in context: inout GraphicsContext) {
        context.fill(Path(roundedRect: CGRect(x: 12, y: 14, width: 22, height: 8), cornerRadius: 4), with: .color(Self.keysColor.opacity(0.55)))
        context.draw(Text("keys").font(.subheadline.weight(.semibold)).foregroundStyle(Self.keysColor), at: CGPoint(x: 40, y: 18), anchor: .leading)
    }
}
