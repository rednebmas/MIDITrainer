import SwiftUI

/// Replay, Start or Stop, and Skip. Icons with captions, so no label can be cut off.
struct SingTransportView: View {
    @ObservedObject var model: SingModel

    private static let mainDiameter = 68.0
    private static let sideDiameter = 52.0

    var body: some View {
        HStack(spacing: 40) {
            sideButton("Replay", systemImage: "speaker.wave.2.fill") { model.replay() }
            mainButton
            sideButton("Skip", systemImage: "forward.end.fill") { model.skip() }
        }
        .padding(.top, 8)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .sensoryFeedback(.impact, trigger: model.isRunning)
    }

    private var mainButton: some View {
        button(
            model.isRunning ? "Stop" : "Start", systemImage: model.isRunning ? "stop.fill" : "play.fill",
            diameter: Self.mainDiameter, fill: model.isRunning ? .red : .accentColor, foreground: .white
        ) {
            if model.isRunning { model.stop() } else { model.start() }
        }
    }

    private func sideButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        button(title, systemImage: systemImage, diameter: Self.sideDiameter, fill: .singSurface, foreground: .primary, action: action)
            .disabled(model.phase != .sing)
            .opacity(model.phase == .sing ? 1 : 0.35)
            .animation(.easeInOut(duration: 0.2), value: model.phase)
    }

    private func button(
        _ title: String, systemImage: String, diameter: Double, fill: Color, foreground: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: diameter * 0.36, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(foreground)
                    .frame(width: diameter, height: diameter)
                    .background(fill, in: .circle)
                    .frame(height: Self.mainDiameter)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(SingPressStyle())
        .accessibilityLabel(title)
    }
}

/// Shrinks a control slightly while it's pressed.
struct SingPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
