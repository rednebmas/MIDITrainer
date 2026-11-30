import SwiftUI

/// The small panel under a section's tempo: what it takes to pass, the tempo, how many beats are covered where
/// he reads ahead, and whether the click runs.
struct TempoPopover: View {
    private static let width = 292.0
    private static let height = 232.0
    private static let coveredRowHeight = 54.0
    private static let spacing = 12.0

    /// How big the panel is for `section`, for placing it on the page.
    static func size(for section: LessonSection) -> CGSize {
        CGSize(width: width, height: height + (section.readsAhead ? coveredRowHeight + spacing : 0))
    }

    @ObservedObject var model: LessonPageModel
    let section: LessonSection

    private var tempo: Int { model.book.tempo(of: section) }
    private var clickOn: Bool { model.book.clickOn(of: section) }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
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
            if let covered = model.book.covered(of: section) {
                coveredRow(covered)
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
        .frame(width: Self.width)
        .lessonGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var requirement: String {
        let passes = section.requirement.cleanPasses
        return "To pass: \(passes) clean \(passes == 1 ? "pass" : "passes") at \(tempo)"
    }

    /// How many beats are covered while he plays, counting from the one he is on: none, up to two full bars.
    private func coveredRow(_ covered: Int) -> some View {
        HStack {
            stepper("minus", label: "Cover one beat fewer", isEnabled: covered > 0) { model.shiftCovered(of: section, by: -1) }
            Spacer()
            VStack(spacing: 0) {
                Text(covered == 0 ? "None" : "\(covered)").font(LessonInk.rounded(30)).monospacedDigit()
                Text(CoveredBeats.caption(covered)).font(.system(size: 13)).foregroundStyle(LessonInk.soft)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            stepper("plus", label: "Cover one more beat", isEnabled: covered < section.mostCovered) {
                model.shiftCovered(of: section, by: 1)
            }
        }
        .frame(height: Self.coveredRowHeight)
    }

    private func step(_ symbol: String, by amount: Int, label: String) -> some View {
        stepper(symbol, label: label) { model.shiftTempo(by: amount) }
    }

    private func stepper(_ symbol: String, label: String, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).frame(width: 56, height: 44)
        }
        .buttonStyle(WellButtonStyle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}
