import CoreMIDI
import Foundation

/// A second CoreMIDI client that listens to every source and hands on each packet untouched,
/// whatever input the rest of the app has selected.
nonisolated final class CoreMIDITap: @unchecked Sendable {
    private let onPacket: @Sendable (CaptureRecord) -> Void
    private let onSetupChange: @Sendable () -> Void
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var connected: Set<MIDIEndpointRef> = []

    init(onPacket: @escaping @Sendable (CaptureRecord) -> Void, onSetupChange: @escaping @Sendable () -> Void) {
        self.onPacket = onPacket
        self.onSetupChange = onSetupChange
        MIDIClientCreateWithBlock("MIDITrainerCapture" as CFString, &client) { [weak self] notification in
            guard notification.pointee.messageID == .msgSetupChanged else { return }
            DispatchQueue.main.async { self?.setupChanged() }
        }
        MIDIInputPortCreateWithBlock(client, "MIDITrainerCaptureInput" as CFString, &port) { packets, connection in
            Self.records(in: packets, from: connection).forEach(onPacket)
        }
        connectNewSources()
    }

    deinit {
        MIDIClientDispose(client)
    }

    private func setupChanged() {
        onSetupChange()
        connectNewSources()
    }

    private func connectNewSources() {
        let sources = (0..<MIDIGetNumberOfSources()).map(MIDIGetSource)
        connected.formIntersection(sources)
        for source in sources where !connected.contains(source) {
            let status = MIDIPortConnectSource(port, source, UnsafeMutableRawPointer(bitPattern: UInt(source)))
            if status == noErr { connected.insert(source) }
        }
    }

    private static func records(in packets: UnsafePointer<MIDIPacketList>, from connection: UnsafeMutableRawPointer?) -> [CaptureRecord] {
        let source = name(of: MIDIEndpointRef(UInt(bitPattern: connection)))
        return packets.unsafeSequence().map { packet in
            let sent = packet.pointee.timeStamp
            return .midi(source: source, transport: .coreMIDI, host: sent == 0 ? mach_absolute_time() : sent, bytes: Array(packet.bytes()))
        }
    }

    private static func name(of endpoint: MIDIEndpointRef) -> String {
        var name: Unmanaged<CFString>?
        MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &name)
        return name?.takeRetainedValue() as String? ?? "Unknown"
    }
}
