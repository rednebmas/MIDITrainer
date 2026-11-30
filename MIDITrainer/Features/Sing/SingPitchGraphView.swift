import SwiftUI

/// Scrolls the sung pitch past the target. Line, zone and grid all derive from the one
/// timeline date, so everything moves rigidly. Faint lines mark the semitones either side, and
/// in Harmony a dashed line marks the root at its true distance from the target.
struct SingPitchGraphView: View {
    static let keysColor = Color.blue

    @ObservedObject var model: SingModel

    private static let visibleSeconds = 5.0
    private static let displayDelay = 0.15
    private static let lineWidth = 4.0
    private static let fadeFraction = 0.45
    private static let headRadius = 6.0
    private static let headInset = 24.0

    var body: some View {
        TimelineView(.animation(paused: !model.isRunning)) { timeline in
            Canvas { context, size in
                drawZone(in: &context, size: size)
                drawLine(in: &context, size: size, now: timeline.date)
            }
        }
        .clipped()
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

    private func horizontal(cents: Double, size: CGSize) -> Path {
        var line = Path()
        line.move(to: CGPoint(x: 0, y: y(cents: cents, size: size)))
        line.addLine(to: CGPoint(x: size.width, y: y(cents: cents, size: size)))
        return line
    }

    private func drawZone(in context: inout GraphicsContext, size: CGSize) {
        drawNeighbors(in: &context, size: size)
        context.fill(Path(zoneRect(size: size)), with: .color(.green.opacity(0.2)))
        context.stroke(horizontal(cents: 0, size: size), with: .color(.green.opacity(0.7)), lineWidth: 1)
        if let target {
            let name = model.prompt?.harmony == nil ? NoteName.label(midiNote: target) : "target"
            let label = Text(name).font(.system(.subheadline, design: .rounded).weight(.bold)).foregroundStyle(.green)
            context.draw(label, at: CGPoint(x: 16, y: zoneRect(size: size).minY - 4), anchor: .bottomLeading)
        }
        if let rootCents = geometry.rootCents { drawRoot(at: rootCents, in: &context, size: size) }
    }

    private func drawNeighbors(in context: inout GraphicsContext, size: CGSize) {
        for semitones in geometry.neighborSemitones {
            let cents = Double(semitones) * 100
            context.stroke(horizontal(cents: cents, size: size), with: .color(.primary.opacity(0.08)), lineWidth: 1)
            guard let target, model.prompt?.harmony == nil else { continue }
            let label = Text(NoteName.label(midiNote: target + semitones)).font(.caption2.weight(.medium)).foregroundStyle(.tertiary)
            context.draw(label, at: CGPoint(x: 16, y: y(cents: cents, size: size) - 3), anchor: .bottomLeading)
        }
    }

    private func drawRoot(at cents: Double, in context: inout GraphicsContext, size: CGSize) {
        context.stroke(
            horizontal(cents: cents, size: size), with: .color(.secondary.opacity(0.6)),
            style: StrokeStyle(lineWidth: 1.5, dash: [6, 6])
        )
        let label = Text("root").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        context.draw(label, at: CGPoint(x: size.width - 16, y: y(cents: cents, size: size) - 4), anchor: .bottomTrailing)
    }

    private func drawLine(in context: inout GraphicsContext, size: CGSize, now: Date) {
        guard let target, let anchor = model.trace.anchor else { return }
        let pointsPerSecond = size.width / Self.visibleSeconds
        let runs = SingGraphGeometry.segments(model.trace.frames, target: target)
        let keyRuns = SingGraphGeometry.keySegments(model.trace.keys, target: target)
        let path = linePath(runs, pointsPerSecond: pointsPerSecond, size: size)
        let elapsed = now.timeIntervalSince(anchor) - Self.displayDelay
        let scroll = CGAffineTransform(translationX: size.width - Self.headInset - elapsed * pointsPerSecond, y: 0)
        let scrolled = path.applying(scroll)
        let style = StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round)
        if !keyRuns.isEmpty {
            let keys = linePath(keyRuns, pointsPerSecond: pointsPerSecond, size: size).applying(scroll)
            context.stroke(keys, with: .color(Self.keysColor.opacity(0.55)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            drawKeysLegend(in: &context)
        }
        let zone = zoneRect(size: size)
        context.stroke(scrolled, with: fading(.orange, width: size.width), style: style)
        if let head = scrolled.currentPoint { drawHead(at: head, color: zone.contains(head) ? .green : .orange, in: &context) }
        context.clip(to: Path(zone))
        context.stroke(scrolled, with: fading(.green, width: size.width), style: style)
    }

    private func fading(_ color: Color, width: CGFloat) -> GraphicsContext.Shading {
        .linearGradient(
            Gradient(colors: [color.opacity(0), color]),
            startPoint: .zero, endPoint: CGPoint(x: width * Self.fadeFraction, y: 0)
        )
    }

    private func drawHead(at point: CGPoint, color: Color, in context: inout GraphicsContext) {
        for (radius, opacity) in [(Self.headRadius * 2, 0.25), (Self.headRadius, 1.0)] {
            let dot = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: dot), with: .color(color.opacity(opacity)))
        }
    }

    private func linePath(_ runs: [[(time: TimeInterval, cents: Double)]], pointsPerSecond: CGFloat, size: CGSize) -> Path {
        var path = Path()
        for run in runs {
            path.addLines(run.map { CGPoint(x: $0.time * pointsPerSecond, y: y(cents: $0.cents, size: size)) })
        }
        return path
    }

    private func drawKeysLegend(in context: inout GraphicsContext) {
        context.fill(Path(roundedRect: CGRect(x: 16, y: 14, width: 22, height: 8), cornerRadius: 4), with: .color(Self.keysColor.opacity(0.55)))
        context.draw(Text("keys").font(.caption.weight(.semibold)).foregroundStyle(Self.keysColor), at: CGPoint(x: 44, y: 18), anchor: .leading)
    }
}
