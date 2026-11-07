import SwiftUI
import UIKit

/// Tells Sam what to do right now, or why a drill can't run.
struct SingPromptView: View {
    @ObservedObject var model: SingModel

    var body: some View {
        VStack(spacing: 6) {
            Text(headline)
                .font(.title2.weight(.semibold))
                .foregroundStyle(model.phase == .sing ? Color.green : Color.primary)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if model.notice == .microphoneDenied, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url)
                    .font(.subheadline.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 80)
    }

    private var noteName: String {
        model.prompt.map { NoteName.label(midiNote: $0.target) } ?? ""
    }

    private var harmony: HarmonyStep? { model.prompt?.harmony }

    private var headline: String {
        switch model.phase {
        case .idle:
            switch model.notice {
            case .microphoneDenied: return "Microphone access is off"
            case .noVoiceHeard: return "Didn't hear you"
            case .audioFailed: return "Couldn't start the microphone"
            case nil: return "Ready"
            }
        case .listenToPiano, .silence: return harmony == nil ? "Listen: \(noteName)" : "Listen to the root"
        case .sing: return harmony?.instruction ?? "Sing \(noteName)"
        case .result: return "Next note coming"
        }
    }

    private var detail: String {
        switch model.notice {
        case .microphoneDenied:
            return "Turn on the microphone for MIDI Trainer in Settings to use Sing. Audio is analyzed on this iPad and is never recorded."
        case .noVoiceHeard:
            return "The drill stopped because no singing came through the mic. Tap Start to try again."
        case .audioFailed:
            return "Another app may be using it, or no input is available. Tap Start to try again."
        case nil:
            return model.isFocused ? "Focus: this note repeats and nothing is saved. Turn Focus off to move on." : idleOrRunningDetail
        }
    }

    private var idleOrRunningDetail: String {
        let range = model.settingsStore.singingRange
        let rangeText = "\(NoteName.label(midiNote: range.lowerBound))–\(NoteName.label(midiNote: range.upperBound))"
        if model.drill == .harmony {
            return "The note you sing stays in \(rangeText). Any octave counts."
        }
        if model.drill == .scale {
            let settings = model.settingsStore.settings
            return "\(settings.key.root.displayName) \(settings.scaleType.storageKey), range \(rangeText). Any octave counts."
        }
        return "Range \(rangeText). Any octave counts."
    }
}
