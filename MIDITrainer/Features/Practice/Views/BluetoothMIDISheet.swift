import SwiftUI

struct BluetoothMIDISheet: View {
    @ObservedObject var model: PracticeModel
    @EnvironmentObject private var connector: BluetoothMIDIConnector
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(connector.discovered) { device in
                        Button {
                            connector.connect(device)
                            model.selectBluetoothDevice(named: device.name)
                        } label: {
                            row(for: device)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    header
                } footer: {
                    Text("Turn on your Bluetooth MIDI device. Once connected, it reconnects automatically whenever it's nearby.")
                }
            }
            .navigationTitle("Bluetooth MIDI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { connector.startDiscovery() }
        .onDisappear { connector.stopDiscovery() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(connector.isPoweredOn ? "Nearby Devices" : "Bluetooth Is Off")
            if connector.isPoweredOn { ProgressView() }
        }
    }

    private func row(for device: BluetoothMIDIDevice) -> some View {
        HStack {
            Image(systemName: "pianokeys")
            Text(device.name)
            Spacer()
            if device.isConnected {
                Image(systemName: "checkmark")
                    .foregroundStyle(.blue)
            }
        }
        .contentShape(Rectangle())
    }
}
