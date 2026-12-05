import SwiftUI

/// A row of a section's tempo panel that is on or off, with a few words under its name when there is
/// something to say.
struct TempoSwitchRow: View {
    static let height = 36.0

    let title: String
    var caption: String? = nil
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 15, weight: .semibold))
                if let caption {
                    Text(caption).font(.system(size: 12)).foregroundStyle(LessonInk.soft)
                }
            }
            .lineLimit(1)
            Spacer()
            Button(isOn ? "On" : "Off", action: toggle)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isOn ? Color.white : LessonInk.ink)
                .frame(width: 64, height: Self.height)
                .background(isOn ? LessonInk.green : LessonInk.switchedOff, in: Capsule())
                .accessibilityLabel("\(title), \(isOn ? "on" : "off")")
                .accessibilityHint(caption ?? "")
        }
        .frame(height: Self.height)
    }
}
