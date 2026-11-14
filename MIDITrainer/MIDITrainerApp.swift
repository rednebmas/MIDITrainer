//
//  MIDITrainerApp.swift
//  MIDITrainer
//
//  Created by Sam Bender on 12/12/25.
//

import SwiftUI

@main
struct MIDITrainerApp: App {
    @StateObject private var midiService = CoreMIDIAdapter()
    @StateObject private var settingsStore = SettingsStore()
    @StateObject private var bluetoothMIDI = BluetoothMIDIConnector()
    @StateObject private var bugReports = BugReportPresenter()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(midiService)
                .environmentObject(settingsStore)
                .environmentObject(bluetoothMIDI)
                .environmentObject(bugReports)
                .onAppear {
                    bugReports.start()
                    midiService.attach(bluetoothMIDI)
                    midiService.start()
                }
                .onDisappear {
                    midiService.stop()
                }
                .onReceive(settingsStore.$lastSelectedOutputName) { name in
                    bluetoothMIDI.follow(deviceNamed: name)
                }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                print("[MIDI] App became active - refreshing endpoints")
                midiService.refreshEndpoints()
                bluetoothMIDI.resume()
                settingsStore.checkForDayRollover()
            }
        }
    }
}
