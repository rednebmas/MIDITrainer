import Combine
import Foundation

extension SingModel {
    static func live(settingsStore: SettingsStore, midiService: MIDIService) -> SingModel {
        let database: Database
        do {
            database = try Database()
        } catch {
            fatalError("Failed to open database: \(error)")
        }
        return SingModel(
            settingsStore: settingsStore, audio: makeAudio(), repository: SingResultRepository(db: database),
            keyboardEvents: keyboardEvents(from: midiService)
        )
    }

    /// The app's one MIDI client, read only: Sing never sends MIDI or changes the connection.
    private static func keyboardEvents(from midiService: MIDIService) -> AnyPublisher<KeyboardEvent, Never> {
        let notes = midiService.noteEvents.map { event -> KeyboardEvent in
            switch event {
            case .noteOn(let note, _): return .noteOn(Int(note))
            case .noteOff(let note): return .noteOff(Int(note))
            }
        }
        let pedal = midiService.sustainEvents.map { KeyboardEvent.sustain(isDown: $0) }
        let events = notes.merge(with: pedal).eraseToAnyPublisher()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-simulatedKeys") {
            return events.merge(with: SimulatedKeyboard.events).eraseToAnyPublisher()
        }
        #endif
        return events
    }

    private static func makeAudio() -> SingAudio {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-simulatedSinging") { return SimulatedSingAudio() }
        #endif
        return LiveSingAudio()
    }
}
