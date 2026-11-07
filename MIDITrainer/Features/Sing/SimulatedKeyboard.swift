#if DEBUG
import Combine
import Foundation

/// Plays A3 for 1.5 s every 5 s, so keyboard awareness can be seen without a MIDI keyboard.
/// Enabled with the `-simulatedKeys` launch argument; Debug only.
enum SimulatedKeyboard {
    private static let note = 57

    static var events: AnyPublisher<KeyboardEvent, Never> {
        Timer.publish(every: 5, on: .main, in: .common).autoconnect()
            .flatMap { _ in
                Just(KeyboardEvent.noteOn(note))
                    .append(Just(KeyboardEvent.noteOff(note)).delay(for: .seconds(1.5), scheduler: DispatchQueue.main))
            }
            .eraseToAnyPublisher()
    }
}
#endif
