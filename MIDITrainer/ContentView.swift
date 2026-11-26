//
//  ContentView.swift
//  MIDITrainer
//
//  Created by Sam Bender on 12/12/25.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var midiService: CoreMIDIAdapter
    @EnvironmentObject private var settingsStore: SettingsStore

    var body: some View {
        TabView {
            PracticeView(midiService: midiService, settingsStore: settingsStore)
                .tabItem {
                    Label("Practice", systemImage: "pianokeys")
                }

            SingView(settingsStore: settingsStore, midiService: midiService)
                .tabItem {
                    Label("Sing", systemImage: "music.mic")
                }

            TunervalView(settingsStore: settingsStore, midiService: midiService)
                .tabItem {
                    Label("Tunerval", systemImage: "tuningfork")
                }

            CardsView(midiService: midiService)
                .tabItem {
                    Label("Cards", systemImage: "rectangle.on.rectangle.angled")
                }

            StatsView()
                .tabItem {
                    Label("Stats", systemImage: "chart.bar.fill")
                }

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
        }
    }
}
