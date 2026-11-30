import SwiftUI
import UIKit

/// Tells Sam what to do right now, how the held note is doing, or why a drill can't run.
struct SingPromptView: View {
    @ObservedObject var model: SingModel

    private static let titleHeight = 68.0
    private static let noteSize = 64.0
    private static let phraseSize = 40.0

    var body: some View {
        VStack(spacing: 4) {
            Text(eyebrow)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .tracking(1.5)
                .foregroundStyle(isSinging ? Color.green : Color.secondary)
                .accessibilityHidden(model.phase == .idle)
            Text(title)
                .font(titleFont)
                .foregroundStyle(isSinging ? Color.green : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .frame(height: Self.titleHeight)
            status
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .animation(.snappy(duration: 0.3), value: title)
        .animation(.easeInOut(duration: 0.2), value: model.phase)
        .accessibilityElement(children: .combine)
    }

    private var status: some View {
        VStack(spacing: 6) {
            Text(hint?.text ?? detail)
                .font(.subheadline.weight(hint == nil ? .regular : .semibold))
                .foregroundStyle(hint?.color ?? .secondary)
            if model.notice == .microphoneDenied, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url)
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    private var isSinging: Bool { model.phase == .sing }
    private var harmony: HarmonyStep? { model.prompt?.harmony }

    private var titleFont: Font {
        if model.notice != nil { return .title2.weight(.semibold) }
        let isNote = model.prompt != nil && harmony == nil
        return .system(size: isNote ? Self.noteSize : Self.phraseSize, weight: .bold, design: .rounded)
    }

    private var eyebrow: String {
        switch model.phase {
        case .idle: return " "
        case .listenToPiano, .silence: return harmony == nil ? "Listen" : "Listen to the root"
        case .sing: return "Sing"
        case .result: return "Next note coming"
        }
    }

    private var title: String {
        switch model.notice {
        case .microphoneDenied: return "Microphone access is off"
        case .noVoiceHeard: return "Didn't hear you"
        case .audioFailed: return "Couldn't start the microphone"
        case nil: break
        }
        guard let prompt = model.prompt else { return "Ready" }
        return prompt.harmony?.heading ?? NoteName.label(midiNote: prompt.target)
    }

    private var hint: (text: String, color: Color)? {
        guard isSinging else { return nil }
        if model.live.keysDown { return ("Keys down: release to be graded", SingPitchGraphView.keysColor) }
        guard let cents = model.live.smoothedCents else { return nil }
        if cents > SungNoteGrade.zoneCents { return ("Sharp: come down", .orange) }
        if cents < -SungNoteGrade.zoneCents { return ("Flat: come up", .orange) }
        return ("In the zone", .green)
    }

    private var detail: String {
        switch model.notice {
        case .microphoneDenied:
            return "Turn on the microphone for MIDI Trainer in Settings to use Sing. Audio is analyzed on this device and is never recorded."
        case .noVoiceHeard:
            return "The drill stopped because no singing came through the mic. Tap Start to try again."
        case .audioFailed:
            return "Another app may be using it, or no input is available. Tap Start to try again."
        case nil:
            return model.isFocused ? "Focus: this note repeats and nothing is saved." : idleOrRunningDetail
        }
    }

    private var idleOrRunningDetail: String {
        let range = model.settingsStore.singingRange
        let rangeText = "\(NoteName.label(midiNote: range.lowerBound))–\(NoteName.label(midiNote: range.upperBound))"
        if model.drill == .harmony {
            return "Your note stays in \(rangeText). Any octave counts."
        }
        if model.drill == .scale {
            let settings = model.settingsStore.settings
            return "\(settings.key.root.displayName) \(settings.scaleType.storageKey), range \(rangeText). Any octave counts."
        }
        return "Range \(rangeText). Any octave counts."
    }
}
