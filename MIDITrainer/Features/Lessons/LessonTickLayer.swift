import UIKit

/// His timing on each note, drawn under the music: a short line where the click is, and a dot left of it when
/// he was early and right of it when late, further out for more. A dot is green on the click, violet early
/// and amber late, pale for a little and strong at the edge of the window; outside the window it is hollow.
/// The time through before the one he is on stays faint until he plays over it. Sam chose this on 2026-12-05
/// from five mockups: the notes keep their green, and the color is only under them.
final class LessonTickLayer: CALayer {
    private enum Hue: Hashable {
        case mark, onTheClick, early(strong: Bool), late(strong: Bool)

        init(_ band: TimingBand, isEarly: Bool) {
            switch band {
            case .tight: self = .onTheClick
            case .near: self = isEarly ? .early(strong: false) : .late(strong: false)
            case .edge, .outside: self = isEarly ? .early(strong: true) : .late(strong: true)
            }
        }

        var color: UIColor {
            switch self {
            case .mark: LessonInk.tickMark
            case .onTheClick: LessonInk.playedNote
            case .early(let strong): strong ? LessonInk.early.strong : LessonInk.early.slight
            case .late(let strong): strong ? LessonInk.late.strong : LessonInk.late.slight
            }
        }
    }

    private struct Look: Hashable {
        let hue: Hue
        var isHollow = false
        var isFaint = false
    }

    /// Sizes on a page 1024 points wide. A dot at the edge of the window is `reach` from the line, and one
    /// outside it stands `beyond` that.
    private static let reach = 13.0
    private static let beyond = 5.0
    private static let radius = 4.2
    private static let markHalfHeight = 4.5
    private static let lineWidth = 1.6
    private static let markWidth = 1.2
    private static let letterSize = 10.5
    private static let faint: Float = 0.3
    private static let popSeconds = 0.3
    private static let popScale = 2.3

    private var shapes: [Look: CAShapeLayer] = [:]
    private var letters: [CATextLayer] = []
    private var shown: [LessonTick] = []

    func show(_ ticks: [LessonTick], labels: [LessonTickLabel], in size: CGSize, traits: UITraitCollection) {
        let scale = size.width / LessonPageLayout.designWidth
        var paths: [Look: CGMutablePath] = [:]
        for tick in ticks { draw(tick, into: &paths, in: size, scale: scale) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for look in Set(shapes.keys).union(paths.keys) {
            style(shape(for: look), look, scale: scale, traits: traits).path = paths[look] ?? CGMutablePath()
        }
        write(labels, in: size, scale: scale, traits: traits)
        CATransaction.commit()
        for tick in ticks where isNew(tick) { pop(tick, in: size, scale: scale, traits: traits) }
        shown = ticks
    }

    private func center(of tick: LessonTick, in size: CGSize) -> CGPoint {
        CGPoint(x: tick.x * size.width, y: tick.y * size.height)
    }

    /// Where a tick's dot is, and how it looks. Nil until he strikes the notes.
    private func dot(of tick: LessonTick, in size: CGSize, scale: Double) -> (at: CGPoint, look: Look, side: Double)? {
        guard let seconds = tick.seconds, let band = tick.band else { return nil }
        let side = seconds < 0 ? -1.0 : 1.0
        let share = max(-1, min(1, seconds / tick.window))
        let offset = band == .outside ? side * (Self.reach + Self.beyond) : share * Self.reach
        let middle = center(of: tick, in: size)
        let look = Look(hue: Hue(band, isEarly: seconds < 0), isHollow: band == .outside, isFaint: tick.isFromBefore)
        return (CGPoint(x: middle.x + offset * scale, y: middle.y), look, side)
    }

    private func draw(_ tick: LessonTick, into paths: inout [Look: CGMutablePath], in size: CGSize, scale: Double) {
        let middle = center(of: tick, in: size)
        let mark = paths[Look(hue: .mark), default: CGMutablePath()]
        mark.move(to: CGPoint(x: middle.x, y: middle.y - Self.markHalfHeight * scale))
        mark.addLine(to: CGPoint(x: middle.x, y: middle.y + Self.markHalfHeight * scale))
        paths[Look(hue: .mark)] = mark
        guard let dot = dot(of: tick, in: size, scale: scale) else { return }
        let radius = Self.radius * scale
        let path = paths[dot.look, default: CGMutablePath()]
        path.move(to: middle)
        path.addLine(to: CGPoint(x: dot.at.x - (dot.look.isHollow ? dot.side * radius : 0), y: middle.y))
        path.addEllipse(in: CGRect(x: dot.at.x - radius, y: dot.at.y - radius, width: 2 * radius, height: 2 * radius))
        paths[dot.look] = path
    }

    private func shape(for look: Look) -> CAShapeLayer {
        if let shape = shapes[look] { return shape }
        let shape = CAShapeLayer()
        shape.lineCap = .round
        shape.zPosition = look.hue == .mark ? 0 : 1
        shape.opacity = look.isFaint ? Self.faint : 1
        addSublayer(shape)
        shapes[look] = shape
        return shape
    }

    private func style(_ shape: CAShapeLayer, _ look: Look, scale: Double, traits: UITraitCollection) -> CAShapeLayer {
        let color = look.hue.color.resolvedColor(with: traits).cgColor
        shape.frame = bounds
        shape.strokeColor = color
        shape.lineWidth = (look.hue == .mark ? Self.markWidth : Self.lineWidth) * scale
        shape.fillColor = look.hue == .mark ? nil : look.isHollow ? LessonInk.paperColor.resolvedColor(with: traits).cgColor : color
        return shape
    }

    private func write(_ labels: [LessonTickLabel], in size: CGSize, scale: Double, traits: UITraitCollection) {
        while letters.count < labels.count {
            let letter = CATextLayer()
            letter.alignmentMode = .center
            letter.font = UIFont.systemFont(ofSize: Self.letterSize, weight: .bold)
            addSublayer(letter)
            letters.append(letter)
        }
        for (index, letter) in letters.enumerated() {
            letter.isHidden = index >= labels.count
            guard index < labels.count else { continue }
            let label = labels[index], height = Self.letterSize * 1.3 * scale
            letter.string = label.text
            letter.fontSize = Self.letterSize * scale
            letter.contentsScale = traits.displayScale
            letter.foregroundColor = LessonInk.tickMark.resolvedColor(with: traits).cgColor
            letter.frame = CGRect(x: label.x * size.width - height, y: label.y * size.height - height / 2, width: 2 * height, height: height)
        }
    }

    /// A dot he has just made: there was none of this time through at its place a moment ago.
    private func isNew(_ tick: LessonTick) -> Bool {
        guard tick.seconds != nil, !tick.isFromBefore else { return false }
        return !shown.isEmpty && !shown.contains { $0.page == tick.page && $0.x == tick.x && $0.y == tick.y && $0.seconds != nil && !$0.isFromBefore }
    }

    /// A new dot lands large and settles, so that it catches his eye as he plays.
    private func pop(_ tick: LessonTick, in size: CGSize, scale: Double, traits: UITraitCollection) {
        guard let dot = dot(of: tick, in: size, scale: scale) else { return }
        let radius = Self.radius * scale
        let ring = CAShapeLayer()
        ring.zPosition = 2
        ring.frame = CGRect(x: dot.at.x - radius, y: dot.at.y - radius, width: 2 * radius, height: 2 * radius)
        ring.path = CGPath(ellipseIn: ring.bounds, transform: nil)
        ring.fillColor = dot.look.hue.color.resolvedColor(with: traits).cgColor
        ring.opacity = 0
        addSublayer(ring)
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = Self.popScale
        grow.toValue = 1
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9
        fade.toValue = 0
        let both = CAAnimationGroup()
        both.animations = [grow, fade]
        both.duration = Self.popSeconds
        both.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
        ring.add(both, forKey: "pop")
        CATransaction.commit()
    }
}
