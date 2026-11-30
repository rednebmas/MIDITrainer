#if DEBUG
import CoreMIDI
import Foundation

/// A keyboard inside the app, for checking features where no real one can be played: the Simulator has no
/// Bluetooth and can't see the Mac's MIDI devices. Its notes arrive through CoreMIDI like any keyboard's.
final class DemoKeyboard {
    static let name = "Demo Keyboard"

    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()

    init() {
        MIDIClientCreate("DemoKeyboard" as CFString, nil, nil, &client)
        MIDISourceCreate(client, Self.name as CFString, &source)
    }

    deinit {
        MIDIClientDispose(client)
    }

    func connect(to keyboard: CoreMIDIAdapter) {
        keyboard.start()
        if let input = keyboard.availableInputs.first(where: { $0.name == Self.name }) { keyboard.connectInput(input) }
    }

    /// Sends one message, stamped with the moment its key was struck.
    func send(_ bytes: [UInt8], at time: UInt64 = mach_absolute_time()) {
        var packets = MIDIPacketList()
        let packet = MIDIPacketListInit(&packets)
        MIDIPacketListAdd(&packets, 1024, packet, time, bytes.count, bytes)
        MIDIReceived(source, &packets)
    }
}
#endif
