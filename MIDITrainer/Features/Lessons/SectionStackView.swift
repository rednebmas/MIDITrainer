import SwiftUI

/// The play button beside a section's music, with the tempo and a dot for each clean pass under it.
struct SectionStackView: View {
    @ObservedObject var model: LessonPageModel
    let section: LessonSection
    let layout: LessonPageLayout

    private var scale: CGFloat { layout.controlScale }
    private var progress: SectionProgress { model.book.progress(of: section) }
    private var isRunning: Bool { model.runningSection?.id == section.id }
    private var isCompact: Bool {
        layout.isCrowded(section.anchor, among: model.lesson.sections.map(\.anchor) + model.lesson.timers.map(\.anchor))
    }

    var body: some View {
        let anchor = layout.point(section.anchor)
        if isCompact {
            HStack(spacing: 3 * scale) {
                button(size: 20)
                details(alignment: .leading)
            }
            .frame(width: max(anchor.x - 4 * scale, 40), alignment: .trailing)
            .position(x: max(anchor.x - 4 * scale, 40) / 2, y: anchor.y)
        } else {
            VStack(spacing: scale) {
                button(size: 30).frame(width: 44 * scale, height: 36 * scale)
                details(alignment: .center)
            }
            .position(x: layout.marginX, y: anchor.y + 20 * scale)
        }
    }

    private func button(size: CGFloat) -> some View {
        Button { model.press(section) } label: {
            SectionButtonFace(state: face, size: size * scale)
                .overlay { if model.celebrating == section.id { CelebrationBurst(scale: scale) } }
                .frame(minWidth: 30, minHeight: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((isRunning ? "Stop " : progress.isPassed ? "Play again: " : "Play ") + section.name)
    }

    private var face: SectionButtonFace.State {
        isRunning ? .stop : progress.isPassed ? .check : .play
    }

    private func details(alignment: HorizontalAlignment) -> some View {
        Button { model.popover = model.popover?.id == section.id ? nil : section } label: {
            VStack(alignment: alignment, spacing: (isCompact ? 1 : 5) * scale) {
                Text("♩ \(model.book.tempo(of: section))")
                    .font(LessonInk.rounded((isCompact ? 10.5 : 13) * scale))
                    .foregroundStyle(model.book.clickOn(of: section) ? LessonInk.ink : LessonInk.faint)
                    .strikethrough(!model.book.clickOn(of: section))
                    .fixedSize()
                PassDots(progress: progress, size: (isCompact ? 5.5 : 8) * scale)
            }
            .padding(.vertical, (isCompact ? 0 : 3) * scale)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tempo \(model.book.tempo(of: section)), \(progress.filled) of \(progress.needed) clean passes for \(section.name)")
    }
}

/// One dot for each clean pass the section asks for: blue as they fill, green once it has passed.
struct PassDots: View {
    let progress: SectionProgress
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 3 / 8) {
            ForEach(0..<progress.needed, id: \.self) { index in
                let isFilled = index < progress.filled
                Circle()
                    .fill(isFilled ? (progress.isPassed ? LessonInk.green : LessonInk.blue) : Color.white)
                    .overlay(Circle().strokeBorder(ring(isFilled), lineWidth: size * 1.5 / 8))
                    .frame(width: size, height: size)
            }
        }
    }

    private func ring(_ isFilled: Bool) -> Color {
        isFilled ? (progress.isPassed ? LessonInk.deepGreen : LessonInk.deepBlue) : LessonInk.faint
    }
}

struct SectionButtonFace: View {
    enum State {
        case play
        case stop
        case check
    }

    let state: State
    let size: CGFloat

    var body: some View {
        switch state {
        case .play:
            GelDisc(symbol: "play.fill", size: size, symbolSize: size * 0.4)
        case .stop:
            GelDisc(symbol: "stop.fill", size: size, symbolSize: size * 0.34, isRaised: false)
                .background(ListeningPulse(size: size))
        case .check:
            GelDisc(symbol: "checkmark", tint: .green, size: size, symbolSize: size * 0.44)
                .transition(.scale(scale: 0.4).animation(.spring(duration: 0.45, bounce: 0.5)))
        }
    }
}

/// The ring that spreads from a button while its section is listening.
struct ListeningPulse: View {
    let size: CGFloat
    @State private var isSpread = false

    var body: some View {
        Circle()
            .stroke(LessonInk.blue.opacity(isSpread ? 0 : 0.55), lineWidth: isSpread ? 1 : size * 0.18)
            .frame(width: size, height: size)
            .scaleEffect(isSpread ? 1.73 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 1.3).repeatForever(autoreverses: false)) { isSpread = true }
            }
    }
}

/// The little celebration when a section is passed: two rings and six sparks leaving the button.
struct CelebrationBurst: View {
    private static let sparks: [(color: Color, delay: Double)] = [
        (LessonInk.green, 0), (LessonInk.blue, 0.05), (Color(hex: "f2b01e"), 0.1),
        (LessonInk.green, 0.03), (LessonInk.blue, 0.08), (Color(hex: "f2b01e"), 0.12)
    ]

    let scale: CGFloat
    @State private var hasBurst = false

    var body: some View {
        ZStack {
            ring(LessonInk.green, delay: 0)
            ring(Color(hex: "f2b01e"), delay: 0.18)
            ForEach(Self.sparks.indices, id: \.self) { index in
                Circle()
                    .fill(Self.sparks[index].color)
                    .frame(width: 6 * scale, height: 6 * scale)
                    .scaleEffect(hasBurst ? 0.5 : 1)
                    .offset(y: (hasBurst ? -46 : -8) * scale)
                    .opacity(hasBurst ? 0 : 1)
                    .rotationEffect(.degrees(Double(index) * 60))
                    .animation(.easeOut(duration: 0.8).delay(Self.sparks[index].delay), value: hasBurst)
            }
        }
        .allowsHitTesting(false)
        .onAppear { hasBurst = true }
    }

    private func ring(_ color: Color, delay: Double) -> some View {
        Circle()
            .strokeBorder(color, lineWidth: 2)
            .frame(width: 30 * scale, height: 30 * scale)
            .scaleEffect(hasBurst ? 3.2 : 0.5)
            .opacity(hasBurst ? 0 : 0.9)
            .animation(.easeOut(duration: 0.9).delay(delay), value: hasBurst)
    }
}
