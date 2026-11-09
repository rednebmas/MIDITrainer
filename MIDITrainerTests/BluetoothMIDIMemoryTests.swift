import XCTest
@testable import MIDITrainer

final class BluetoothMIDIMemoryTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "BluetoothMIDIMemoryTests")
        defaults.removePersistentDomain(forName: "BluetoothMIDIMemoryTests")
    }

    func testPeripheralNamesMatchTheirMIDIEndpoint() {
        XCTAssertTrue(BluetoothMIDIMemory.matches(peripheralName: "MD-BT01", endpointName: "MD-BT01"))
        XCTAssertTrue(BluetoothMIDIMemory.matches(peripheralName: "md-bt01", endpointName: "MD-BT01 Bluetooth"))
        XCTAssertTrue(BluetoothMIDIMemory.matches(peripheralName: "MD-BT01 Bluetooth", endpointName: "MD-BT01"))
        XCTAssertFalse(BluetoothMIDIMemory.matches(peripheralName: "WIDI Jack", endpointName: "MD-BT01"))
        XCTAssertFalse(BluetoothMIDIMemory.matches(peripheralName: nil, endpointName: "MD-BT01"))
        XCTAssertFalse(BluetoothMIDIMemory.matches(peripheralName: "", endpointName: "MD-BT01"))
    }

    func testRemembersThePeripheralForEachDeviceName() {
        let memory = BluetoothMIDIMemory(defaults: defaults)
        let id = UUID()
        memory.remember(id, forDeviceNamed: "MD-BT01")
        XCTAssertEqual(BluetoothMIDIMemory(defaults: defaults).peripheralID(forDeviceNamed: "MD-BT01"), id)
        XCTAssertNil(memory.peripheralID(forDeviceNamed: "WIDI Jack"))
    }

    func testRememberingAgainReplacesThePeripheral() {
        let memory = BluetoothMIDIMemory(defaults: defaults)
        let replacement = UUID()
        memory.remember(UUID(), forDeviceNamed: "MD-BT01")
        memory.remember(replacement, forDeviceNamed: "MD-BT01")
        XCTAssertEqual(memory.peripheralID(forDeviceNamed: "MD-BT01"), replacement)
    }
}
