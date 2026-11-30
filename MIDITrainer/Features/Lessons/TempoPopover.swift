import SwiftUI

/// The small panel under a section's tempo: what it takes to pass, the tempo, and whether the click runs.
struct TempoPopover: View {
    static let size = CGSize(width: 292, height: 232)

    @ObservedObject var model: LessonPageModel
    let section: LessonSection

    private var tempo: Int { model.book.tempo(of: section) }
    private var clickOn: Bool { model.book.clickOn(of: section) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(section.name).font(.system(size: 16, weight: .bold)).lineLimit(1)
                Text(requirement).font(.system(size: 14)).foregroundStyle(LessonInk.soft)
            }
            HStack {
                step("minus", by: -LessonPageModel.tempoStep, label: "Slower")
                Spacer()
                Text("♩ \(tempo)").font(LessonInk.rounded(30)).monospacedDigit()
                Spacer()
                step("plus", by: LessonPageModel.tempoStep, label: "Faster")
            }
            HStack {
                Text("Click while I play").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button(clickOn ? "On" : "Off") { model.toggleClick(of: section) }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(clickOn ? Color.white : LessonInk.ink)
                    .frame(width: 64, height: 36)
                    .background(clickOn ? LessonInk.green : LessonInk.switchedOff, in: Capsule())
                    .accessibilityLabel("Click while I play, \(clickOn ? "on" : "off")")
            }
            HStack(spacing: 8) {
                Button(action: model.openMetronome) { Text("Metronome").frame(maxWidth: .infinity, minHeight: 44) }
                    .buttonStyle(WellButtonStyle())
                Button { model.popover = nil } label: { Text("Done").frame(maxWidth: .infinity, minHeight: 44) }
                    .buttonStyle(WellButtonStyle(isDark: true))
            }
            .font(.system(size: 15, weight: .semibold))
        }
        .buttonStyle(.plain)
        .foregroundStyle(LessonInk.ink)
        .padding(14)
        .frame(width: Self.size.width)
        .lessonGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var requirement: String {
        let passes = section.requirement.cleanPasses
        return "To pass: \(passes) clean \(passes == 1 ? "pass" : "passes") at \(tempo)"
    }

    private func step(_ symbol: String, by amount: Int, label: String) -> some View {
        Button { model.shiftTempo(by: amount) } label: {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).frame(width: 56, height: 44)
        }
        .buttonStyle(WellButtonStyle())
        .accessibilityLabel(label)
    }
}
