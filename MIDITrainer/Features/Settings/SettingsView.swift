import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var midiService: CoreMIDIAdapter
    @State private var draft: PracticeSettingsSnapshot = PracticeSettingsSnapshot()
    @State private var isListeningForHotkey: Bool = false

    private let allOctaves = Array(1...7)

    var body: some View {
        NavigationStack {
            Form {
                Section("Scheduling") {
                    Picker("Question Mode", selection: $settingsStore.schedulerMode) {
                        ForEach(SchedulerMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    Text(settingsStore.schedulerMode.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if settingsStore.schedulerMode == .weaknessFocused {
                        Toggle("Limit to current settings", isOn: $settingsStore.weaknessMatchExactSettings)

                        Text(settingsStore.weaknessMatchExactSettings
                            ? "Only shows weaknesses matching current BPM, length, degrees, and octaves"
                            : "Shows all weaknesses for this key and scale")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        WeaknessQueueDebugView(settings: draft, matchExactSettings: settingsStore.weaknessMatchExactSettings)
                    }

                    if settingsStore.schedulerMode == .adaptive {
                        VStack(alignment: .leading) {
                            Text("Target accuracy: \(Int((settingsStore.adaptiveTargetAccuracy * 100).rounded()))%")
                            Slider(value: $settingsStore.adaptiveTargetAccuracy, in: 0.65...0.95, step: 0.01)
                        }

                        Text("Melodies are chosen so your first-guess accuracy stays near the target — harder when you run hot, easier when you run cold")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Toggle("Missed drill resets its variations", isOn: $settingsStore.adaptiveResetSiblingsOnMiss)

                        Text(settingsStore.adaptiveResetSiblingsOnMiss
                            ? "Failing any variation of a drill (original, up, down) resets progress on all three"
                            : "Each drill variation keeps its own streak independently")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Key & Scale") {
                    Picker("Key", selection: Binding(get: { draft.key.root }, set: { draft = updateKey($0) })) {
                        ForEach(NoteName.allCases, id: \.self) { name in
                            Text(name.displayName).tag(name)
                        }
                    }

                    Picker("Scale", selection: $draft.scaleType) {
                        ForEach(ScaleType.allCases, id: \.self) { scale in
                            Text(scale.storageKey.capitalized).tag(scale)
                        }
                    }
                }

                Section("Melody") {
                    Picker("Source", selection: $draft.melodySourceType) {
                        ForEach(MelodySourceType.allCases, id: \.self) { source in
                            Text(source.displayName).tag(source)
                        }
                    }

                    if draft.melodySourceType == .random {
                        Toggle("Weight by error rate", isOn: $settingsStore.weightIntervalsByErrorRate)

                        Text(settingsStore.weightIntervalsByErrorRate
                            ? "Favors intervals you struggle with most"
                            : "Equal probability for all intervals")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(lengthRangeLabel)
                        HStack {
                            Text("\(draft.melodyLengthMin)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
                            Slider(
                                value: Binding(
                                    get: { Double(draft.melodyLengthMin) },
                                    set: { draft.melodyLengthMin = Int($0) }
                                ),
                                in: 1...12,
                                step: 1
                            )
                            Slider(
                                value: Binding(
                                    get: { Double(draft.melodyLengthMax) },
                                    set: { draft.melodyLengthMax = max(draft.melodyLengthMin, Int($0)) }
                                ),
                                in: 1...12,
                                step: 1
                            )
                            Text("\(draft.melodyLengthMax)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
                        }
                    }

                    if let description = melodySourceDescription {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Stepper("BPM: \(draft.bpm)", value: $draft.bpm, in: 40...200)
                }

                // Show chord accompaniment settings when using a source with chords
                if draft.melodySourceType.hasChords {
                    Section("Chord Accompaniment") {
                        Toggle("Play chords", isOn: $settingsStore.chordAccompanimentEnabled)
                        Toggle("Show chord symbols", isOn: $settingsStore.showChordSymbols)

                        if settingsStore.chordAccompanimentEnabled {
                            Toggle("Loop during input", isOn: $settingsStore.chordLoopDuringInput)

                            Text(settingsStore.chordLoopDuringInput
                                ? "Chords will loop while you play back the melody"
                                : "Chords only play during initial melody playback")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Picker("Voicing", selection: $settingsStore.chordVoicingStyle) {
                                ForEach(ChordVoicingStyle.allCases, id: \.self) { style in
                                    Text(style.displayName).tag(style)
                                }
                            }
                        }
                    }
                }

                Section("Octaves") {
                    ForEach(allOctaves, id: \.self) { octave in
                        Toggle("Octave \(octave)", isOn: Binding(
                            get: { draft.allowedOctaves.contains(octave) },
                            set: { isOn in
                                draft = updateOctave(octave, isOn: isOn)
                            }
                        ))
                    }

                    Toggle("Octave matters", isOn: $settingsStore.octaveMatters)

                    Text(settingsStore.octaveMatters
                        ? "Must play the exact octave shown"
                        : "Only pitch class matters (any octave accepted)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Excluded degrees") {
                    ForEach(ScaleDegree.allCases, id: \.self) { degree in
                        Toggle("Degree \(degree.rawValue)", isOn: Binding(
                            get: { draft.excludedDegrees.contains(degree) },
                            set: { isOn in
                                draft = updateExcluded(degree, isOn: isOn)
                            }
                        ))
                    }
                }

                Section("Replay Hotkeys") {
                    ForEach(settingsStore.replayHotkeyNotes.sorted(), id: \.self) { note in
                        HStack {
                            Text(midiNoteName(note))
                            Spacer()
                            Button("Remove", role: .destructive) {
                                settingsStore.replayHotkeyNotes.remove(note)
                            }
                        }
                    }

                    if settingsStore.replayHotkeyNotes.isEmpty && !isListeningForHotkey {
                        Text("Not set")
                            .foregroundStyle(.secondary)
                    }

                    if isListeningForHotkey {
                        Text("Press a key...")
                            .foregroundStyle(.secondary)
                    }

                    Button(isListeningForHotkey ? "Cancel" : "Add Key") {
                        isListeningForHotkey.toggle()
                    }
                }
                .onReceive(midiService.noteEvents) { event in
                    guard isListeningForHotkey else { return }
                    if case .noteOn(let noteNumber, _) = event {
                        settingsStore.replayHotkeyNotes.insert(noteNumber)
                        isListeningForHotkey = false
                    }
                }

                Section("Display") {
                    Toggle("Show note orbs", isOn: $settingsStore.showNoteOrbs)

                    Text(settingsStore.showNoteOrbs
                        ? "Shows progress through the melody"
                        : "Shows status text only")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Singing") {
                    Stepper(
                        "Lowest note: \(NoteName.label(midiNote: settingsStore.singingRangeLow))",
                        value: $settingsStore.singingRangeLow,
                        in: PianoSamplePlayer.sampledNotes.lowerBound...(settingsStore.singingRangeHigh - 1)
                    )
                    Stepper(
                        "Highest note: \(NoteName.label(midiNote: settingsStore.singingRangeHigh))",
                        value: $settingsStore.singingRangeHigh,
                        in: (settingsStore.singingRangeLow + 1)...PianoSamplePlayer.sampledNotes.upperBound
                    )
                }

                Section {
                    NavigationLink {
                        AdvancedSettingsView()
                    } label: {
                        Text("Advanced")
                    }

                    NavigationLink {
                        AcknowledgementsView()
                    } label: {
                        Text("Acknowledgements")
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                draft = settingsStore.settings
            }
            .onChange(of: settingsStore.settings) { newValue in
                draft = newValue
            }
            .onDisappear {
                settingsStore.update(draft)
            }
        }
    }

    private func updateKey(_ note: NoteName) -> PracticeSettingsSnapshot {
        PracticeSettingsSnapshot(
            key: Key(root: note),
            scaleType: draft.scaleType,
            excludedDegrees: draft.excludedDegrees,
            allowedOctaves: draft.allowedOctaves,
            melodyLength: draft.melodyLength,
            bpm: draft.bpm,
            melodySourceType: draft.melodySourceType,
            melodyLengthMin: draft.melodyLengthMin,
            melodyLengthMax: draft.melodyLengthMax
        )
    }

    private func updateOctave(_ octave: Int, isOn: Bool) -> PracticeSettingsSnapshot {
        var octaves = Set(draft.allowedOctaves)
        if isOn {
            octaves.insert(octave)
        } else {
            octaves.remove(octave)
        }
        let sorted = octaves.sorted()
        return PracticeSettingsSnapshot(
            key: draft.key,
            scaleType: draft.scaleType,
            excludedDegrees: draft.excludedDegrees,
            allowedOctaves: sorted.isEmpty ? draft.allowedOctaves : sorted,
            melodyLength: draft.melodyLength,
            bpm: draft.bpm,
            melodySourceType: draft.melodySourceType,
            melodyLengthMin: draft.melodyLengthMin,
            melodyLengthMax: draft.melodyLengthMax
        )
    }

    private func updateExcluded(_ degree: ScaleDegree, isOn: Bool) -> PracticeSettingsSnapshot {
        var excluded = draft.excludedDegrees
        if isOn {
            excluded.insert(degree)
        } else {
            excluded.remove(degree)
        }
        return PracticeSettingsSnapshot(
            key: draft.key,
            scaleType: draft.scaleType,
            excludedDegrees: excluded,
            allowedOctaves: draft.allowedOctaves,
            melodyLength: draft.melodyLength,
            bpm: draft.bpm,
            melodySourceType: draft.melodySourceType,
            melodyLengthMin: draft.melodyLengthMin,
            melodyLengthMax: draft.melodyLengthMax
        )
    }

    private var lengthRangeLabel: String {
        if draft.melodyLengthMin == draft.melodyLengthMax {
            return "Length: \(draft.melodyLengthMin) notes"
        } else {
            return "Length: \(draft.melodyLengthMin)-\(draft.melodyLengthMax) notes"
        }
    }

    private var melodySourceDescription: String? {
        switch draft.melodySourceType {
        case .random:
            return nil
        case .pop909:
            return "\(matchingMelodyCount) matching melodies from 909 pop songs from the POP909 dataset"
        case .billboard:
            return "\(matchingMelodyCount) matching melodies from Billboard Year-End #1-5 hits, 1950-2022"
        case .weimarJazz:
            return "\(matchingMelodyCount) matching melodies from 456 jazz solo transcriptions (Weimar Jazz Database)"
        }
    }

    private var matchingMelodyCount: Int {
        guard draft.melodySourceType.isRealMelody else { return 0 }

        let scale = Scale(key: draft.key, type: draft.scaleType)
        let allowedDegrees = ScaleDegree.allCases.filter { !draft.excludedDegrees.contains($0) }
        let lengthRange = draft.melodyLengthMin...draft.melodyLengthMax

        switch draft.melodySourceType {
        case .weimarJazz:
            let source = AccompaniedMelodySource(library: MelodyLibrary.weimarJazz)
            return source.countMatchingPhrases(
                lengthRange: lengthRange,
                scale: scale,
                allowedDegrees: allowedDegrees,
                allowedOctaves: draft.allowedOctaves
            )
        case .pop909, .billboard:
            let library = MelodyLibrary.library(for: draft.melodySourceType)
            let source = RealMelodySource(library: library)
            return source.countMatchingPhrases(
                lengthRange: lengthRange,
                scale: scale,
                allowedDegrees: allowedDegrees,
                allowedOctaves: draft.allowedOctaves
            )
        case .random:
            return 0
        }
    }

    private func midiNoteName(_ note: UInt8) -> String {
        NoteName.label(midiNote: Int(note))
    }
}
