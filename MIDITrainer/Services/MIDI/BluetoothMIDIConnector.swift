import Combine
import CoreBluetooth
import Foundation

struct BluetoothMIDIDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let isConnected: Bool
}

final class BluetoothMIDIConnector: NSObject, ObservableObject {
    private static let midiService = BluetoothMIDILink.service

    @Published private(set) var link: BluetoothMIDILink?
    @Published private(set) var discovered: [BluetoothMIDIDevice] = []
    @Published private(set) var isPoweredOn = false

    private let memory: BluetoothMIDIMemory
    private var central: CBCentralManager?
    private var deviceName: String?
    private var peripheral: CBPeripheral?
    private var isDiscovering = false
    private var nearby: [UUID: CBPeripheral] = [:]
    private var pendingLink: BluetoothMIDILink?

    init(memory: BluetoothMIDIMemory = BluetoothMIDIMemory()) {
        self.memory = memory
    }

    func follow(deviceNamed name: String?) {
        guard name != deviceName else { return }
        deviceName = name
        if let name, let peripheral, BluetoothMIDIMemory.matches(peripheralName: peripheral.name, endpointName: name) {
            return memory.remember(peripheral.identifier, forDeviceNamed: name)
        }
        release()
        if let name, mayUseBluetooth(for: name) { createCentralIfNeeded() }
        connectIfPossible()
    }

    private func mayUseBluetooth(for name: String) -> Bool {
        CBManager.authorization == .allowedAlways || memory.peripheralID(forDeviceNamed: name) != nil
    }

    func connect(_ device: BluetoothMIDIDevice) {
        guard let found = nearby[device.id] else { return }
        if deviceName != device.name { release() }
        deviceName = device.name
        adopt(found)
    }

    func startDiscovery() {
        isDiscovering = true
        createCentralIfNeeded()
        updateScan()
    }

    func stopDiscovery() {
        isDiscovering = false
        updateScan()
    }

    func resume() {
        connectIfPossible()
    }

    private func createCentralIfNeeded() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: nil)
    }

    private func connectIfPossible() {
        guard let central, central.state == .poweredOn, let deviceName else { return updateScan() }
        if let peripheral {
            if peripheral.state == .disconnected { central.connect(peripheral) }
        } else if let known = knownPeripheral(named: deviceName, in: central) {
            adopt(known)
        }
        updateScan()
    }

    private var needsScan: Bool {
        isDiscovering || (deviceName != nil && peripheral == nil)
    }

    private func updateScan() {
        guard let central, central.state == .poweredOn else { return }
        if needsScan, !central.isScanning {
            listConnectedPeripherals(in: central)
            central.scanForPeripherals(withServices: [Self.midiService])
        } else if !needsScan, central.isScanning {
            central.stopScan()
        }
    }

    private func knownPeripheral(named name: String, in central: CBCentralManager) -> CBPeripheral? {
        let remembered = memory.peripheralID(forDeviceNamed: name)
            .flatMap { central.retrievePeripherals(withIdentifiers: [$0]).first }
        return remembered ?? central.retrieveConnectedPeripherals(withServices: [Self.midiService])
            .first { BluetoothMIDIMemory.matches(peripheralName: $0.name, endpointName: name) }
    }

    private func listConnectedPeripherals(in central: CBCentralManager) {
        for found in central.retrieveConnectedPeripherals(withServices: [Self.midiService]) {
            nearby[found.identifier] = found
        }
        publishDiscovered()
    }

    private func adopt(_ found: CBPeripheral) {
        guard let central, let deviceName else { return }
        peripheral = found
        nearby[found.identifier] = found
        memory.remember(found.identifier, forDeviceNamed: deviceName)
        print("[BLE-MIDI] Waiting to connect to '\(found.name ?? deviceName)'")
        central.connect(found)
        updateScan()
        publishDiscovered()
    }

    private func release() {
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        pendingLink = nil
        link = nil
    }

    private func publishDiscovered() {
        discovered = nearby.values
            .compactMap { found in
                found.name.map { BluetoothMIDIDevice(id: found.identifier, name: $0, isConnected: found.state == .connected) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension BluetoothMIDIConnector: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        print("[BLE-MIDI] Bluetooth state: \(central.state.rawValue)")
        isPoweredOn = central.state == .poweredOn
        connectIfPossible()
    }

    func centralManager(_ central: CBCentralManager, didDiscover found: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        nearby[found.identifier] = found
        publishDiscovered()
        let name = found.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
        guard peripheral == nil, let deviceName,
              BluetoothMIDIMemory.matches(peripheralName: name, endpointName: deviceName) else { return }
        adopt(found)
    }

    func centralManager(_ central: CBCentralManager, didConnect connected: CBPeripheral) {
        print("[BLE-MIDI] Connected to '\(connected.name ?? "?")'")
        publishDiscovered()
        guard connected == peripheral else { return }
        pendingLink = BluetoothMIDILink(peripheral: connected) { [weak self] ready in
            guard self?.pendingLink === ready else { return }
            self?.link = ready
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect failed: CBPeripheral, error: Error?) {
        print("[BLE-MIDI] Connect failed: \(String(describing: error))")
        connectIfPossible()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral lost: CBPeripheral, error: Error?) {
        print("[BLE-MIDI] Disconnected from '\(lost.name ?? "?")'")
        if lost == peripheral {
            pendingLink = nil
            link = nil
        }
        publishDiscovered()
        connectIfPossible()
    }
}
