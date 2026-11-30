import SwiftUI

/// The bars on repeat, at the top of the page while nothing is playing: which they are, play, and let them go.
/// It sits off the music, where the button it replaces covered the chords of the line below.
struct RepeatPillView: View {
    @ObservedObject var model: LessonPageModel
    let selection: BarSelection
    let section: LessonSection

    var body: some View {
        HStack(spacing: 2) {
            Label(selection.repeatLabel, systemImage: "repeat")
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .padding(.trailing, 8)
            Button { model.play(section) } label: {
                GelDisc(symbol: "play.fill", size: 30, symbolSize: 12).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Play \(selection.label)")
            Button(action: model.clearSelection) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(LessonInk.well, in: Circle())
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Stop repeating these bars")
        }
        .buttonStyle(.plain)
        .font(LessonInk.rounded(15, .semibold))
        .foregroundStyle(LessonInk.ink)
        .padding(.leading, 16)
        .frame(height: 44)
        .lessonGlass(in: Capsule())
    }
}
