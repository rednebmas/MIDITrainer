import SwiftUI

/// A setting that is one key of the MIDI keyboard: tap Set, then press the key.
struct KeyboardKeyRow: View {
    let title: String
    @Binding var key: Int?
    @EnvironmentObject private var midiService: CoreMIDIAdapter
    @State private var isListening = false

    var body: some View {
        HStack(spacing: 16) {
            Text(title)
            Spacer()
            Text(isListening ? "Press a key…" : key.map(NoteName.label(midiNote:)) ?? "Not set")
                .foregroundStyle(.secondary)
            if key != nil, !isListening {
                Button("Clear", role: .destructive) { key = nil }
            }
            Button(isListening ? "Cancel" : "Set") { isListening.toggle() }
        }
        .buttonStyle(.borderless)
        .learnsKey(from: midiService, while: $isListening) { key = Int($0) }
    }
}

extension View {
    /// While `isListening`, hands the next key struck on the MIDI keyboard to `learn` and stops listening.
    func learnsKey(from keyboard: CoreMIDIAdapter, while isListening: Binding<Bool>, _ learn: @escaping (UInt8) -> Void) -> some View {
        onReceive(keyboard.noteEvents) { event in
            guard isListening.wrappedValue, case .noteOn(let note, _) = event else { return }
            learn(note)
            isListening.wrappedValue = false
        }
    }
}
