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
    @StateObject private var bluetoothMIDI: BluetoothMIDIConnector
    @StateObject private var bugReports = BugReportPresenter()
    @StateObject private var cards: CardsModel
    @StateObject private var practiceSync: PracticeSyncModel
    @StateObject private var learningDeck = LearningDeckStore()
    @StateObject private var lessons = LessonLibrary()
    @Environment(\.scenePhase) private var scenePhase
    private let capture: MIDICapture?
    private let playThrough: KeyboardPlayThrough
    private let spotify: SpotifyRemote?
    #if DEBUG
    private let demo: CaptureDemo?
    #endif

    init() {
        let midiService = CoreMIDIAdapter()
        let settingsStore = SettingsStore()
        _midiService = StateObject(wrappedValue: midiService)
        _settingsStore = StateObject(wrappedValue: settingsStore)
        _practiceSync = StateObject(wrappedValue: PracticeSyncModel(settingsStore: settingsStore))
        let cards = CardsModel(midiService: midiService)
        _cards = StateObject(wrappedValue: cards)
        let bluetooth = BluetoothMIDIConnector()
        _bluetoothMIDI = StateObject(wrappedValue: bluetooth)
        bluetooth.follow(deviceNamed: settingsStore.lastSelectedOutputName)
        capture = Self.isHostingUnitTests ? nil : MIDICapture(keyboard: midiService, bluetooth: bluetooth, settings: settingsStore, cards: cards)
        playThrough = KeyboardPlayThrough(keyboard: midiService, settings: settingsStore)
        spotify = Self.isHostingUnitTests ? nil : SpotifyRemote.live(keyboard: midiService, settings: settingsStore)
        if let spotify {
            capture?.mark(pressesOf: spotify)
            capture?.mark(songsOf: spotify.songs)
        }
        #if DEBUG
        demo = CaptureDemo.ifRequested(keyboard: midiService)
        #endif
    }

    /// Unit tests run inside the app, which must not ask Memory Flash anything or record their MIDI.
    private static var isHostingUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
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
                .environmentObject(lessons)
                .environment(\.spotify, spotify)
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
                Task { await lessons.refresh() }
            } else if newPhase == .background {
                practiceSync.appEnteredBackground()
            }
        }
    }
}
