import Combine
import CoreMIDI
import Foundation
import os
import UIKit

private func midiNotifyCallback(notification: UnsafePointer<MIDINotification>, refCon: UnsafeMutableRawPointer?) {
    print("[MIDI] midiNotifyCallback")
    guard let refCon = refCon else { return }
    let adapter = Unmanaged<CoreMIDIAdapter>.fromOpaque(refCon).takeUnretainedValue()
    adapter.handleNotification(notification)
}

final class CoreMIDIAdapter: ObservableObject, MIDIService, TimedNoteSource {
    @Published private(set) var availableInputs: [MIDIEndpoint] = []
    @Published private(set) var connectedInputs: [MIDIEndpoint] = []
    @Published private(set) var availableOutputs: [MIDIEndpoint] = []
    @Published private(set) var selectedOutput: MIDIEndpoint?
    @Published private(set) var isScanning: Bool = true

    var availableInputsPublisher: AnyPublisher<[MIDIEndpoint], Never> { $availableInputs.eraseToAnyPublisher() }
    var connectedInputsPublisher: AnyPublisher<[MIDIEndpoint], Never> { $connectedInputs.eraseToAnyPublisher() }
    var availableOutputsPublisher: AnyPublisher<[MIDIEndpoint], Never> { $availableOutputs.eraseToAnyPublisher() }
    var selectedOutputPublisher: AnyPublisher<MIDIEndpoint?, Never> { $selectedOutput.eraseToAnyPublisher() }
    var isScanningPublisher: AnyPublisher<Bool, Never> { $isScanning.eraseToAnyPublisher() }
    var noteEvents: AnyPublisher<MIDINoteEvent, Never> { noteSubject.eraseToAnyPublisher() }
    var sustainEvents: AnyPublisher<Bool, Never> { sustainSubject.eraseToAnyPublisher() }
    /// Every note from the keyboard, in the foreground and the background alike.
    var playedNotes: AnyPublisher<MIDINoteEvent, Never> { playedSubject.eraseToAnyPublisher() }
    /// The note-ons of `noteEvents`, each with when its key was struck.
    var timedNotes: AnyPublisher<TimedNote, Never> { timedSubject.eraseToAnyPublisher() }
    /// Each press of a command key, in the foreground and the background alike.
    var commandPresses: AnyPublisher<UInt8, Never> { commandSubject.eraseToAnyPublisher() }

    private let commandSubject = PassthroughSubject<UInt8, Never>()
    private let commandKeys = OSAllocatedUnfairLock(initialState: Set<UInt8>())
    private let noteSubject = PassthroughSubject<MIDINoteEvent, Never>()
    private let playedSubject = PassthroughSubject<MIDINoteEvent, Never>()
    private let timedSubject = PassthroughSubject<TimedNote, Never>()
    private let sustainSubject = PassthroughSubject<Bool, Never>()

    private var client = MIDIClientRef()
    private var inputPort = MIDIPortRef()
    private var outputPort = MIDIPortRef()

    private var sourceRefs: [MIDIUniqueID: MIDIEndpointRef] = [:]
    private var destinationRefs: [MIDIUniqueID: MIDIEndpointRef] = [:]
    private var connectedSourceIDs: Set<MIDIUniqueID> = []
    private var selectedOutputID: MIDIUniqueID?
    private var desiredInputIDs: Set<MIDIUniqueID> = []
    private var pendingRefresh: DispatchWorkItem?
    private var bluetoothLink: BluetoothMIDILink?
    private var bluetoothLinkSubscription: AnyCancellable?
    private var bluetoothMessageSubscription: AnyCancellable?
    private var bluetoothClock = BLEMIDIClock()
    /// One for each CoreMIDI source, by its connection. Only the thread CoreMIDI delivers packets on uses them.
    private var packetClocks: [UInt: PacketClock] = [:]
    private var lifecycle: Set<AnyCancellable> = []

    init() {
        forwardsNoteOns = UIApplication.shared.applicationState != .background
        for (change, isForeground) in [(UIApplication.didEnterBackgroundNotification, false), (UIApplication.willEnterForegroundNotification, true)] {
            NotificationCenter.default.publisher(for: change)
                .sink { [weak self] _ in self?.forwardsNoteOns = isForeground }
                .store(in: &lifecycle)
        }
    }

    /// The client's notify callback holds an unretained pointer to this adapter, so the client must not outlive it.
    deinit {
        if client != 0 { MIDIClientDispose(client) }
    }

    func attach(_ bluetooth: BluetoothMIDIConnector) {
        bluetoothLinkSubscription = bluetooth.$link
            .sink { [weak self] link in self?.useBluetoothLink(link) }
    }

    private func useBluetoothLink(_ link: BluetoothMIDILink?) {
        bluetoothLink = link
        bluetoothClock = BLEMIDIClock()
        bluetoothMessageSubscription = link?.messages
            .sink { [weak self] delivery in self?.receiveBluetooth(delivery) }
        refreshEndpointsInternal()
    }

    private func receiveBluetooth(_ delivery: BluetoothMIDILink.Delivery) {
        let struck = bluetoothClock.place(delivery.messages.map(\.stamp), received: delivery.received * 1000)
        guard let id = bluetoothLink?.endpoint.id, desiredInputIDs.contains(id) else { return }
        for (message, milliseconds) in zip(delivery.messages, struck) {
            parseMessages(message.bytes, at: milliseconds / 1000)
        }
    }

    private var bluetoothEndpoints: [MIDIEndpoint] {
        bluetoothLink.map { [$0.endpoint] } ?? []
    }

    func start() {
        print("[MIDI] start() called")
        createClientIfNeeded()
        refreshEndpointsInternal()
    }

    func stop() {
        disconnectAllSources()
        selectedOutputID = nil
    }

    func restart() {
        disconnectAllSources()
        desiredInputIDs.removeAll()
        selectedOutputID = nil
        refreshEndpointsInternal()
    }

    func refreshEndpoints() {
        print("[MIDI] refreshEndpoints() called")
        refreshEndpointsInternal()
    }

    func selectOutput(_ endpoint: MIDIEndpoint?) {
        selectedOutputID = endpoint?.id
        updatePublishedState()
    }

    func connectInput(_ endpoint: MIDIEndpoint) {
        desiredInputIDs.insert(endpoint.id)
        refreshEndpointsInternal()
    }

    func disconnectInput(_ endpoint: MIDIEndpoint) {
        desiredInputIDs.remove(endpoint.id)
        if let ref = sourceRefs[endpoint.id] {
            MIDIPortDisconnectSource(inputPort, ref)
        }
        connectedSourceIDs.remove(endpoint.id)
        updatePublishedState()
    }

    func send(noteOn noteNumber: UInt8, velocity: UInt8, channel: Int) {
        let statusByte = UInt8(0x90 + (channel & 0x0F))
        sendMessage([statusByte, noteNumber, velocity])
    }

    func send(noteOff noteNumber: UInt8, channel: Int) {
        let statusByte = UInt8(0x80 + (channel & 0x0F))
        sendMessage([statusByte, noteNumber, 0])
    }

    func send(pitchBend value: UInt16, channel: Int) {
        let statusByte = UInt8(0xE0 + (channel & 0x0F))
        sendMessage([statusByte, UInt8(value & 0x7F), UInt8((value >> 7) & 0x7F)])
    }

    func injectNoteEvent(_ event: MIDINoteEvent) {
        send(event, at: HostClock.now())
    }

    private func sendMessage(_ bytes: [UInt8]) {
        if let bluetoothLink, bluetoothLink.endpoint.id == selectedOutputID {
            return bluetoothLink.send(bytes)
        }
        guard
            let selectedOutputID,
            let destination = destinationRefs[selectedOutputID]
        else { return }

        var packetList = MIDIPacketList()
        let packet = MIDIPacketListInit(&packetList)
        let timestamp: MIDITimeStamp = 0
        MIDIPacketListAdd(&packetList, 1024, packet, timestamp, bytes.count, bytes)
        MIDISend(outputPort, destination, &packetList)
    }

    private func createClientIfNeeded() {
        guard client == 0 else {
            print("[MIDI] createClientIfNeeded() - client already exists")
            return
        }

        print("[MIDI] createClientIfNeeded() - creating new MIDI client with C-style callback")
        let refCon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        let clientStatus = MIDIClientCreate(
            "MIDITrainerClient" as CFString,
            midiNotifyCallback,
            refCon,
            &client
        )
        print("[MIDI] MIDIClientCreate status: \(clientStatus) (0 = success)")

        let inputStatus = MIDIInputPortCreateWithBlock(client, "MIDITrainerInput" as CFString, &inputPort) { [weak self] packetList, connection in
            self?.handlePacketList(packetList, from: UInt(bitPattern: connection))
        }
        print("[MIDI] MIDIInputPortCreateWithBlock status: \(inputStatus)")

        let outputStatus = MIDIOutputPortCreate(client, "MIDITrainerOutput" as CFString, &outputPort)
        print("[MIDI] MIDIOutputPortCreate status: \(outputStatus)")
    }

    private func refreshEndpointsInternal() {
        let sources = collectSources()
        let destinations = collectDestinations()

        print("[MIDI] refreshEndpointsInternal() - Found \(sources.count) sources, \(destinations.count) destinations")
        for source in sources {
            print("[MIDI]   Source: '\(source.info.name)' id=\(source.info.id) offline=\(source.info.isOffline)")
        }
        for dest in destinations {
            print("[MIDI]   Destination: '\(dest.info.name)' id=\(dest.info.id) offline=\(dest.info.isOffline)")
        }

        sourceRefs = Dictionary(uniqueKeysWithValues: sources.map { ($0.info.id, $0.ref) })
        destinationRefs = Dictionary(uniqueKeysWithValues: destinations.map { ($0.info.id, $0.ref) })

        reconnect(to: sources)
        pruneDisconnectedSources(currentSources: sources)
        let availableOutputs = destinations.map(\.info) + bluetoothEndpoints
        updateSelectionIfNeeded(destinations: availableOutputs)

        let availableInputs = sources.map(\.info) + bluetoothEndpoints
        let connectedInputs = sources.compactMap { connectedSourceIDs.contains($0.info.id) ? $0.info : nil }
            + bluetoothEndpoints.filter { desiredInputIDs.contains($0.id) }

        print("[MIDI] Publishing: \(availableInputs.count) inputs, \(connectedInputs.count) connected, \(availableOutputs.count) outputs, selectedID=\(String(describing: selectedOutputID))")

        self.availableInputs = availableInputs
        self.connectedInputs = connectedInputs
        self.availableOutputs = availableOutputs
        self.selectedOutput = availableOutputs.first(where: { $0.id == selectedOutputID })
        self.isScanning = false
    }

    private func reconnect(to sources: [EndpointHandle]) {
        for handle in sources where desiredInputIDs.contains(handle.info.id) && !connectedSourceIDs.contains(handle.info.id) {
            let status = MIDIPortConnectSource(inputPort, handle.ref, UnsafeMutableRawPointer(bitPattern: UInt(handle.ref)))
            if status == noErr {
                connectedSourceIDs.insert(handle.info.id)
            }
        }
    }

    private func pruneDisconnectedSources(currentSources: [EndpointHandle]) {
        let currentIDs = Set(currentSources.map { $0.info.id })
        let allowedIDs = desiredInputIDs.intersection(currentIDs)
        let removed = connectedSourceIDs.subtracting(allowedIDs)
        for removedID in removed {
            if let ref = sourceRefs[removedID] {
                MIDIPortDisconnectSource(inputPort, ref)
            }
            connectedSourceIDs.remove(removedID)
        }
    }

    private func seedDesiredInputsIfNeeded(from sources: [EndpointHandle]) {}

    private func updateSelectionIfNeeded(destinations: [MIDIEndpoint]) {
        guard let currentID = selectedOutputID else { return }

        if let selectedDevice = destinations.first(where: { $0.id == currentID }),
           !selectedDevice.isOffline {
            return
        }

        selectedOutputID = nil
        updatePublishedState()
    }

    private func updatePublishedState() {
        selectedOutput = availableOutputs.first(where: { $0.id == selectedOutputID })
    }

    private func disconnectAllSources() {
        for id in connectedSourceIDs {
            if let ref = sourceRefs[id] {
                MIDIPortDisconnectSource(inputPort, ref)
            }
        }
        connectedSourceIDs.removeAll()
        connectedInputs = []
    }

    private func collectSources() -> [EndpointHandle] {
        let count = MIDIGetNumberOfSources()
        var handles: [EndpointHandle] = []
        for index in 0..<count {
            let source = MIDIGetSource(index)
            if let info = endpointInfo(for: source) {
                handles.append(EndpointHandle(info: info, ref: source))
            }
        }
        return handles
    }

    private func collectDestinations() -> [EndpointHandle] {
        let count = MIDIGetNumberOfDestinations()
        var handles: [EndpointHandle] = []
        for index in 0..<count {
            let destination = MIDIGetDestination(index)
            if let info = endpointInfo(for: destination) {
                handles.append(EndpointHandle(info: info, ref: destination))
            }
        }
        return handles
    }

    private func endpointInfo(for ref: MIDIEndpointRef) -> MIDIEndpoint? {
        let uniqueID = integerProperty(for: ref, property: kMIDIPropertyUniqueID)
        guard uniqueID != 0 else { return nil }

        let name = stringProperty(for: ref, property: kMIDIPropertyDisplayName)
            ?? stringProperty(for: ref, property: kMIDIPropertyName)
            ?? "Unknown"

        let isOffline = integerProperty(for: ref, property: kMIDIPropertyOffline) != 0

        return MIDIEndpoint(id: uniqueID, name: name, isOffline: isOffline)
    }

    private func integerProperty(for ref: MIDIObjectRef, property: CFString) -> MIDIUniqueID {
        var value = MIDIUniqueID()
        MIDIObjectGetIntegerProperty(ref, property, &value)
        return value
    }

    private func stringProperty(for ref: MIDIObjectRef, property: CFString) -> String? {
        var unmanagedString: Unmanaged<CFString>?
        let status = MIDIObjectGetStringProperty(ref, property, &unmanagedString)
        guard status == noErr, let cfString = unmanagedString?.takeRetainedValue() else {
            return nil
        }
        return cfString as String
    }

    func handleNotification(_ notificationPtr: UnsafePointer<MIDINotification>) {
        let notification = notificationPtr.pointee
        print("[MIDI] Notification received: \(notification.messageID.rawValue) (\(notificationName(notification.messageID)))")

        switch notification.messageID {
        case .msgObjectAdded:
            let addNotification = notificationPtr.withMemoryRebound(to: MIDIObjectAddRemoveNotification.self, capacity: 1) { $0.pointee }
            print("[MIDI]   Object added - childType: \(addNotification.childType)")
            scheduleRefresh()
        case .msgObjectRemoved:
            let removeNotification = notificationPtr.withMemoryRebound(to: MIDIObjectAddRemoveNotification.self, capacity: 1) { $0.pointee }
            print("[MIDI]   Object removed - childType: \(removeNotification.childType)")
            scheduleRefresh()
        case .msgPropertyChanged:
            print("[MIDI]   Property changed")
            scheduleRefresh()
        case .msgSetupChanged:
            print("[MIDI]   Setup changed")
            scheduleRefresh()
        default:
            break
        }
    }

    private func scheduleRefresh() {
        pendingRefresh?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.refreshEndpoints()
        }
        pendingRefresh = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: workItem)
    }

    private func notificationName(_ id: MIDINotificationMessageID) -> String {
        switch id {
        case .msgSetupChanged: return "setupChanged"
        case .msgObjectAdded: return "objectAdded"
        case .msgObjectRemoved: return "objectRemoved"
        case .msgPropertyChanged: return "propertyChanged"
        case .msgThruConnectionsChanged: return "thruConnectionsChanged"
        case .msgSerialPortOwnerChanged: return "serialPortOwnerChanged"
        case .msgIOError: return "ioError"
        @unknown default: return "unknown"
        }
    }

    private func handlePacketList(_ packetList: UnsafePointer<MIDIPacketList>, from source: UInt) {
        let received = HostClock.now()
        let mutableList = UnsafeMutablePointer(mutating: packetList)
        var packetPointer = withUnsafeMutablePointer(to: &mutableList.pointee.packet) { $0 }

        for _ in 0..<mutableList.pointee.numPackets {
            let packet = packetPointer.pointee
            let stamped = packet.timeStamp == 0 ? received : HostClock.seconds(ticks: packet.timeStamp)
            parseMessages(packetBytes(packet), at: packetClocks[source, default: PacketClock()].place(stamped: stamped, received: received))
            packetPointer = MIDIPacketNext(packetPointer)
        }
    }

    private func packetBytes(_ packet: MIDIPacket) -> [UInt8] {
        let length = Int(packet.length)
        return withUnsafePointer(to: packet.data) {
            $0.withMemoryRebound(to: UInt8.self, capacity: length) { pointer in
                Array(UnsafeBufferPointer(start: pointer, count: length))
            }
        }
    }

    private func parseMessages(_ bytes: [UInt8], at time: TimeInterval) {
        var index = 0
        while index < bytes.count {
            let status = bytes[index]
            guard status & 0x80 != 0 else {
                index += 1
                continue
            }

            let length = messageLength(status)
            guard index + length <= bytes.count else { break }

            if length >= 3 {
                let data1 = bytes[index + 1]
                let data2 = bytes[index + 2]
                if let event = noteEvent(status: status, data1: data1, data2: data2) {
                    forward(event, at: time)
                } else if status & 0xF0 == 0xB0, data1 == Self.sustainController {
                    sustainSubject.send(data2 >= 64)
                }
            }

            index += length
        }
    }

    /// Off while the app is in the background, where it now keeps running: keys played for another app
    /// must not answer a question here. Releases still flow, so held keys stay accurate.
    var forwardsNoteOns = true

    /// A command key runs something outside the app, so it is never a note: no feature hears it struck or
    /// lifted, and each press goes to `commandPresses`, in the background too.
    func claim(commandKeys keys: Set<UInt8>) {
        commandKeys.withLock { $0 = keys }
    }

    private func forward(_ event: MIDINoteEvent, at time: TimeInterval) {
        playedSubject.send(event)
        if commandKeys.withLock({ $0.contains(event.noteNumber) }) {
            if case .noteOn = event { commandSubject.send(event.noteNumber) }
            return
        }
        if case .noteOn = event, !forwardsNoteOns { return }
        send(event, at: time)
    }

    private func send(_ event: MIDINoteEvent, at time: TimeInterval) {
        noteSubject.send(event)
        if case .noteOn(let note, let velocity) = event {
            timedSubject.send(TimedNote(note: note, velocity: velocity, time: time))
        }
    }

    private static let sustainController: UInt8 = 64

    private func messageLength(_ status: UInt8) -> Int {
        switch status & 0xF0 {
        case 0xC0, 0xD0:
            return 2 // program change, channel pressure
        case 0x80, 0x90, 0xA0, 0xB0, 0xE0:
            return 3 // note on/off, poly pressure, CC, pitch bend
        default:
            return 1 // system messages or unsupported
        }
    }

    private func noteEvent(status: UInt8, data1: UInt8, data2: UInt8) -> MIDINoteEvent? {
        switch status & 0xF0 {
        case 0x90:
            return data2 == 0 ? .noteOff(noteNumber: data1) : .noteOn(noteNumber: data1, velocity: data2)
        case 0x80:
            return .noteOff(noteNumber: data1)
        default:
            return nil
        }
    }
}

private struct EndpointHandle {
    let info: MIDIEndpoint
    let ref: MIDIEndpointRef
}
