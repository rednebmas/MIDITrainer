import SwiftUI

/// Scrolls the sung pitch past the target. Line, zone and grid all derive from the one
/// timeline date, so everything moves rigidly. In Harmony a faint line marks the root where
/// it would sit in the nearest octave, since any octave of the sung note counts.
struct SingPitchGraphView: View {
    @ObservedObject var model: SingModel

    private static let minimumVisibleCents = 150.0
    private static let rootMarginCents = 75.0
    private static let visibleSeconds = 5.0
    private static let displayDelay = 0.15
    private static let lineBreakCents = 100.0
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

    private var rootCents: Double? {
        guard let prompt = model.prompt, let root = prompt.harmony?.root else { return nil }
        return PitchMath.wrappedSemitones(Double(root), from: Double(prompt.target)) * 100
    }

    private var visibleCents: Double {
        max(Self.minimumVisibleCents, abs(rootCents ?? 0) + Self.rootMarginCents)
    }

    private func y(cents: Double, size: CGSize) -> CGFloat {
        size.height / 2 * (1 - cents / visibleCents)
    }

    private func zoneRect(size: CGSize) -> CGRect {
        let top = y(cents: SungNoteGrade.zoneCents, size: size)
        return CGRect(x: 0, y: top, width: size.width, height: y(cents: -SungNoteGrade.zoneCents, size: size) - top)
    }

    private func drawZone(in context: inout GraphicsContext, size: CGSize) {
        context.fill(Path(zoneRect(size: size)), with: .color(.green.opacity(0.25)))
        var center = Path()
        center.move(to: CGPoint(x: 0, y: size.height / 2))
        center.addLine(to: CGPoint(x: size.width, y: size.height / 2))
        context.stroke(center, with: .color(.green.opacity(0.7)), lineWidth: 1)
        if let target {
            let name = model.prompt?.harmony == nil ? NoteName.label(midiNote: target) : "target"
            let label = Text(name).font(.headline).foregroundStyle(.green)
            context.draw(label, at: CGPoint(x: 12, y: size.height / 2 - 4), anchor: .bottomLeading)
        }
        if let rootCents { drawRoot(at: rootCents, in: &context, size: size) }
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
        let path = linePath(target: target, pointsPerSecond: pointsPerSecond, size: size)
        let elapsed = now.timeIntervalSince(anchor) - Self.displayDelay
        let scroll = CGAffineTransform(translationX: size.width - elapsed * pointsPerSecond, y: 0)
        let scrolled = path.applying(scroll)
        let style = StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round)
        context.stroke(scrolled, with: .color(.orange), style: style)
        context.clip(to: Path(zoneRect(size: size)))
        context.stroke(scrolled, with: .color(.green), style: style)
    }

    private func linePath(target: Int, pointsPerSecond: CGFloat, size: CGSize) -> Path {
        var path = Path()
        var previous: Double?
        for frame in model.trace.frames {
            guard let midi = frame.midi else {
                previous = nil
                continue
            }
            let cents = PitchMath.wrappedSemitones(midi, from: Double(target)) * 100
            let point = CGPoint(x: frame.time * pointsPerSecond, y: y(cents: cents, size: size))
            if let previous, abs(cents - previous) < Self.lineBreakCents {
                path.addLine(to: point)
            } else {
                path.move(to: point)
            }
            previous = cents
        }
        return path
    }
}
