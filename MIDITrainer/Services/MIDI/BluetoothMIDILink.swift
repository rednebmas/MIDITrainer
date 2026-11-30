import Combine
import CoreBluetooth
import Foundation

final class BluetoothMIDILink: NSObject {
    /// The channel messages of one packet, with when the packet arrived on `HostClock`.
    struct Delivery {
        let messages: [BLEMIDIPacket.Stamped]
        let received: TimeInterval
    }

    static let service = CBUUID(string: "03B80E5A-EDE8-4B33-A751-6CE34EC4C700")
    private static let dataIO = CBUUID(string: "7772E5DB-3868-4112-A1A9-F2669D106BF3")

    let endpoint: MIDIEndpoint
    var messages: AnyPublisher<Delivery, Never> { messageSubject.eraseToAnyPublisher() }
    var packets: AnyPublisher<[UInt8], Never> { packetSubject.eraseToAnyPublisher() }

    private let peripheral: CBPeripheral
    private let onReady: (BluetoothMIDILink) -> Void
    private let messageSubject = PassthroughSubject<Delivery, Never>()
    private let packetSubject = PassthroughSubject<[UInt8], Never>()
    private var dataIO: CBCharacteristic?
    private var isReady = false

    init(peripheral: CBPeripheral, onReady: @escaping (BluetoothMIDILink) -> Void) {
        self.peripheral = peripheral
        self.onReady = onReady
        endpoint = MIDIEndpoint(
            id: BLEMIDIPacket.endpointID(for: peripheral.identifier),
            name: peripheral.name ?? "Bluetooth MIDI",
            isOffline: false
        )
        super.init()
        peripheral.delegate = self
        peripheral.discoverServices([Self.service])
    }

    func send(_ message: [UInt8]) {
        guard let dataIO else { return }
        let type: CBCharacteristicWriteType = dataIO.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(Data(BLEMIDIPacket.packet(for: message)), for: dataIO, type: type)
    }
}

extension BluetoothMIDILink: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            return print("[BLE-MIDI] No MIDI service: \(String(describing: error))")
        }
        peripheral.discoverCharacteristics([Self.dataIO], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristic = service.characteristics?.first(where: { $0.uuid == Self.dataIO }) else {
            return print("[BLE-MIDI] No MIDI data characteristic: \(String(describing: error))")
        }
        dataIO = characteristic
        peripheral.setNotifyValue(true, for: characteristic)
        if characteristic.isNotifying { becomeReady() }
    }

    /// A keyboard handed back by iOS after a relaunch is already subscribed, and may not report it again.
    private func becomeReady() {
        guard !isReady else { return }
        isReady = true
        onReady(self)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        print("[BLE-MIDI] Subscribed: \(characteristic.isNotifying) error: \(String(describing: error))")
        if characteristic.isNotifying { becomeReady() }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let value = characteristic.value else { return }
        let received = HostClock.now()
        let packet = [UInt8](value)
        packetSubject.send(packet)
        let messages = BLEMIDIPacket.stamped(from: packet)
        if !messages.isEmpty { messageSubject.send(Delivery(messages: messages, received: received)) }
    }
}
