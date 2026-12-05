import SwiftUI

#if DEBUG
/// A soft light where his eyes are, with a bigger glow trailing it, and the dots of a calibration.
struct GazeOverlay: View {
    @ObservedObject var model: LessonPageModel

    var body: some View {
        GazeLayer(gaze: model.gaze, showsStatus: !model.showsControls)
    }
}

private struct GazeLayer: View {
    @ObservedObject var gaze: LessonGaze
    let showsStatus: Bool

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack {
                if let step = gaze.step {
                    GazeCalibrationView(gaze: gaze, step: step, origin: origin, size: proxy.size)
                } else {
                    lights(origin)
                    status
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(gaze.step != nil)
        .animation(.easeOut(duration: 0.4), value: gaze.point == nil)
        .animation(.easeOut(duration: 0.3), value: statusWords)
    }

    @ViewBuilder
    private func lights(_ origin: CGPoint) -> some View {
        if let halo = gaze.halo {
            GazeGlow(diameter: 420, strength: 0.4).position(x: halo.x - origin.x, y: halo.y - origin.y)
        }
        if let point = gaze.point {
            GazeGlow(diameter: 150, strength: 0.85).position(x: point.x - origin.x, y: point.y - origin.y)
        }
    }

    /// Never a blank screen with the eyes on: it says when it cannot see them.
    @ViewBuilder
    private var status: some View {
        if let words = statusWords {
            Label(words, systemImage: "eye.trianglebadge.exclamationmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(LessonInk.ink)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .lessonGlass(in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 30)
                .padding(.leading, 20)
                .transition(.opacity)
        }
    }

    private var statusWords: String? {
        guard showsStatus else { return nil }
        if gaze.calibrationFailed { return "Calibration didn't see your eyes. Calibrate again" }
        return LessonGaze.isAvailable && gaze.isOn && !gaze.seesEyes ? "Looking for your eyes…" : nil
    }
}

private struct GazeGlow: View {
    let diameter: CGFloat
    let strength: Double
    @State private var breathing = false

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [LessonInk.gaze.opacity(strength), LessonInk.gaze.opacity(0)], center: .center, startRadius: 0, endRadius: diameter / 2))
            .frame(width: diameter, height: diameter)
            .scaleEffect(breathing ? 1.08 : 0.94)
            .transition(.opacity)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breathing = true }
            }
    }
}

/// One dot at a time to look at, shrinking as the camera's guesses are gathered.
private struct GazeCalibrationView: View {
    @ObservedObject var gaze: LessonGaze
    let step: GazeCalibrationRun.Step
    let origin: CGPoint
    let size: CGSize

    var body: some View {
        ZStack {
            LessonInk.paper.opacity(0.9)
            VStack(spacing: 14) {
                Text("Sit as you play and look at the dot").font(LessonInk.rounded(20, .semibold))
                Text(gaze.seesEyes ? "Eyes found" : "Can't see your eyes yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(gaze.seesEyes ? LessonInk.greenText : LessonInk.soft)
                Button("Cancel", action: gaze.cancelCalibration).buttonStyle(.bordered)
            }
            .foregroundStyle(LessonInk.ink)
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
            .lessonGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .position(x: size.width / 2, y: size.height / 2 + (step.index == 0 ? 120 : 0))
            dot
        }
    }

    private var dot: some View {
        ZStack {
            Circle().stroke(LessonInk.gaze.opacity(0.35), lineWidth: 3).frame(width: 56, height: 56)
            Circle().fill(LessonInk.gaze).frame(width: 18, height: 18)
            Circle().trim(from: 0, to: step.progress)
                .stroke(LessonInk.gaze, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 56, height: 56)
        }
        .position(x: step.target.x - origin.x, y: step.target.y - origin.y)
        .animation(.easeInOut(duration: 0.35), value: step.index)
    }
}

/// Turns the light on and off and calibrates it, in the lesson's controls.
struct GazePill: View {
    @ObservedObject var gaze: LessonGaze

    var body: some View {
        HStack(spacing: 10) {
            Button(action: gaze.toggle) {
                Label(gaze.isOn ? "Eyes on" : "Eyes off", systemImage: gaze.isOn ? "eye" : "eye.slash")
                    .font(.system(size: 15, weight: .semibold))
            }
            if gaze.isOn {
                Button("Calibrate", action: gaze.calibrate).font(.system(size: 15, weight: .semibold))
                if let error = gaze.calibrationError {
                    Text("±\(Int(error)) pt").font(.system(size: 13)).foregroundStyle(LessonInk.soft).monospacedDigit()
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(LessonInk.ink)
        .padding(.horizontal, 16)
        .frame(height: 44)
        .lessonGlass(in: Capsule())
        .opacity(LessonGaze.isAvailable ? 1 : 0.4)
        .disabled(!LessonGaze.isAvailable)
    }
}
#endif

extension View {
    /// Tells the gaze where the page is on the screen (debug builds).
    func gazeSheet(_ model: LessonPageModel) -> some View {
        #if DEBUG
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.gaze.sheetFrame = $0 }
        #else
        self
        #endif
    }
}
