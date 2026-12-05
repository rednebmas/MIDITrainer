import Combine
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
    /// It hears every key, one that is a command key and no longer a note included, so that key can be given
    /// another job. The key is learned on the main queue, after the keyboard has finished with the press: learned
    /// while the press was still being handed on, a key given a command would run it at once.
    func learnsKey(from keyboard: CoreMIDIAdapter, while isListening: Binding<Bool>, _ learn: @escaping (UInt8) -> Void) -> some View {
        onReceive(keyboard.playedNotes.receive(on: DispatchQueue.main)) { event in
            guard isListening.wrappedValue, case .noteOn(let note, _) = event else { return }
            learn(note)
            isListening.wrappedValue = false
        }
    }
}
