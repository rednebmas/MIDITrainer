#if DEBUG
import CoreMIDI
import Foundation

/// A keyboard inside the app, for checking features where no real one can be played: the Simulator has no
/// Bluetooth and can't see the Mac's MIDI devices. Its notes arrive through CoreMIDI like any keyboard's.
/// It can be the keyboard the app sends to as well (`hear`), and then keeps what it is sent. It sends
/// nothing of that back, as a keyboard does not.
final class DemoKeyboard {
    static let name = "Demo Keyboard"
    /// What the app has sent it since launch: a line for each message, with when it arrived on the host
    /// clock, in seconds, and its bytes.
    static let heard = FileManager.default.temporaryDirectory.appendingPathComponent("demo-keyboard-heard.log")
    private static let log: FileHandle? = {
        FileManager.default.createFile(atPath: heard.path, contents: nil)
        return try? FileHandle(forWritingTo: heard)
    }()

    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()
    private var destination = MIDIEndpointRef()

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

    /// Becomes the keyboard the app sends its notes to.
    func hear(from keyboard: CoreMIDIAdapter) {
        if destination == 0 {
            MIDIDestinationCreateWithBlock(client, Self.name as CFString, &destination) { packets, _ in Self.keep(packets) }
        }
        var id = MIDIUniqueID()
        MIDIObjectGetIntegerProperty(destination, kMIDIPropertyUniqueID, &id)
        keyboard.refreshEndpoints()
        if let output = keyboard.availableOutputs.first(where: { $0.id == id }) { keyboard.selectOutput(output) }
    }

    private static func keep(_ packets: UnsafePointer<MIDIPacketList>) {
        let arrived = HostClock.now()
        for packet in packets.unsafeSequence() {
            let bytes = packet.bytes().map { String(format: "%02x", $0) }.joined()
            log?.write(Data("\(arrived) \(bytes)\n".utf8))
        }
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
