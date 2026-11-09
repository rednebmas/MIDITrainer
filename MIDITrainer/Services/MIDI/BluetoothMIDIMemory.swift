import Foundation

nonisolated struct BluetoothMIDIMemory {
    private let defaults: UserDefaults
    private static let key = "com.sambender.miditrainer.bluetoothPeripheralIDs"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func matches(peripheralName: String?, endpointName: String) -> Bool {
        guard let peripheral = peripheralName?.lowercased(), !peripheral.isEmpty else { return false }
        let endpoint = endpointName.lowercased()
        return endpoint.contains(peripheral) || peripheral.contains(endpoint)
    }

    func peripheralID(forDeviceNamed name: String) -> UUID? {
        storedIDs[name].flatMap(UUID.init(uuidString:))
    }

    func remember(_ id: UUID, forDeviceNamed name: String) {
        var ids = storedIDs
        ids[name] = id.uuidString
        defaults.set(ids, forKey: Self.key)
    }

    private var storedIDs: [String: String] {
        defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
    }
}
