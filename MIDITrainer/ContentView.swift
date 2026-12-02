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
    @EnvironmentObject private var learningDeck: LearningDeckStore
    @EnvironmentObject private var lessons: LessonLibrary
    @State private var tab = Tab.practice

    private enum Tab {
        case practice, sing, tunerval, cards, lessons, stats, settings
    }

    var body: some View {
        TabView(selection: $tab) {
            PracticeView(midiService: midiService, settingsStore: settingsStore, learningDeck: learningDeck, isSelected: tab == .practice)
                .tabItem {
                    Label("Practice", systemImage: "pianokeys")
                }
                .tag(Tab.practice)

            SingView(settingsStore: settingsStore, midiService: midiService)
                .tabItem {
                    Label("Sing", systemImage: "music.mic")
                }
                .tag(Tab.sing)

            TunervalView(settingsStore: settingsStore, midiService: midiService)
                .tabItem {
                    Label("Tunerval", systemImage: "tuningfork")
                }
                .tag(Tab.tunerval)

            CardsView()
                .tabItem {
                    Label("Cards", systemImage: "rectangle.on.rectangle.angled")
                }
                .tag(Tab.cards)

            LessonsView()
                .tabItem {
                    Label("Lessons", systemImage: "music.note.list")
                }
                .tag(Tab.lessons)

            StatsView()
                .tabItem {
                    Label("Stats", systemImage: "chart.bar.fill")
                }
                .tag(Tab.stats)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(Tab.settings)
        }
        .onOpenURL(perform: open)
        .onAppear {
            if lessons.showing != nil { tab = .lessons }
        }
    }

    /// A calendar event's link opens that night's lesson.
    private func open(_ url: URL) {
        guard let lessonId = LessonLink.lessonId(in: url) else { return }
        tab = .lessons
        Task { await lessons.open(lessonId: lessonId) }
    }
}
