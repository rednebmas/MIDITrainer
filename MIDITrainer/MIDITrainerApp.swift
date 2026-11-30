//
//  MIDITrainerApp.swift
//  MIDITrainer
//
//  Created by Sam Bender on 12/12/25.
//

import SwiftUI

@main
struct MIDITrainerApp: App {
    @StateObject private var midiService: CoreMIDIAdapter
    @StateObject private var settingsStore: SettingsStore
    @StateObject private var bluetoothMIDI = BluetoothMIDIConnector()
    @StateObject private var bugReports = BugReportPresenter()
    @StateObject private var cards: CardsModel
    @StateObject private var practiceSync: PracticeSyncModel
    @StateObject private var learningDeck = LearningDeckStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let midiService = CoreMIDIAdapter()
        let settingsStore = SettingsStore()
        _midiService = StateObject(wrappedValue: midiService)
        _settingsStore = StateObject(wrappedValue: settingsStore)
        _practiceSync = StateObject(wrappedValue: PracticeSyncModel(settingsStore: settingsStore))
        _cards = StateObject(wrappedValue: CardsModel(midiService: midiService))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(midiService)
                .environmentObject(settingsStore)
                .environmentObject(bluetoothMIDI)
                .environmentObject(bugReports)
                .environmentObject(cards)
                .environmentObject(practiceSync)
                .environmentObject(learningDeck)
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
                learningDeck.importPending()
                practiceSync.appBecameActive()
            } else if newPhase == .background {
                practiceSync.appEnteredBackground()
            }
        }
    }
}
