import SwiftUI

/// What is playing, at the top of the page: the section, its clock, the tempo, the pass he is on, and stop.
struct RunPillView: View {
    @ObservedObject var model: LessonPageModel
    let run: SectionPlayer.Run

    var body: some View {
        HStack(spacing: 12) {
            Text(run.section.name).lineLimit(1)
            TimelineView(.periodic(from: .now, by: 1)) { moment in
                Text(LessonTime.clock(model.book.seconds(on: run.section.id, at: moment.date))).monospacedDigit()
            }
            Text(setting)
            if let progress = progressText {
                Text(progress).foregroundStyle(LessonInk.greenText)
            }
            Button(action: model.stop) {
                GelDisc(symbol: "stop.fill", size: 30, symbolSize: 10, isRaised: false).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop listening")
        }
        .font(LessonInk.rounded(15, .semibold))
        .foregroundStyle(LessonInk.ink)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(height: 44)
        .lessonGlass(in: Capsule())
    }

    /// How he is playing it: the tempo, the click when it is off, the voicing where there is a choice, the beats
    /// covered when he reads ahead, and the keyboard when it plays the notes too.
    private var setting: String {
        let parts = [
            "♩ \(run.tempo)", run.clickOn ? nil : "no click", run.section.voicing, CoveredBeats.label(run.beatsCovered),
            run.playAlong ? "keyboard playing" : nil
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    /// With no keyboard connected there is nothing to count, so only the click and the clock run. Nor is there
    /// while the keyboard plays the notes too, when no pass fills a dot.
    private var progressText: String? {
        if let selection = run.selection { return selection.repeatLabel }
        guard model.hasKeyboard, !run.playAlong else { return nil }
        let needed = run.section.requirement.cleanPasses
        let done = model.book.progress(of: run.section).done
        return done >= needed ? "pass \(run.pass)" : "pass \(min(done + 1, needed)) of \(needed)"
    }
}
