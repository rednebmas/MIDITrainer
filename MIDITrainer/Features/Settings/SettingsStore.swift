import CoreMIDI
import Foundation
import Combine

struct DeviceSettings: Codable, Equatable {
    var playSamplesForMIDIInput: Bool = false
}

final class SettingsStore: ObservableObject {
    @Published var settings: PracticeSettingsSnapshot {
        didSet { save(settings) }
    }
    @Published var replayHotkeyNotes: Set<UInt8> {
        didSet {
            if replayHotkeyNotes.isEmpty {
                defaults.removeObject(forKey: replayHotkeyNotesKey)
            } else {
                defaults.set(replayHotkeyNotes.map(Int.init).sorted(), forKey: replayHotkeyNotesKey)
            }
            free(Set(replayHotkeyNotes.map(Int.init)), from: \.spotify)
        }
    }
    @Published var schedulerMode: SchedulerMode {
        didSet { defaults.set(schedulerMode.rawValue, forKey: schedulerModeKey) }
    }
    /// The unique ID of the last selected MIDI output device
    @Published var lastSelectedOutputID: MIDIUniqueID? {
        didSet {
            if let id = lastSelectedOutputID {
                defaults.set(Int(id), forKey: lastOutputIDKey)
            } else {
                defaults.removeObject(forKey: lastOutputIDKey)
            }
        }
    }
    /// The display name of the last selected MIDI output device (for matching if ID changes)
    @Published var lastSelectedOutputName: String? {
        didSet {
            defaults.set(lastSelectedOutputName, forKey: lastOutputNameKey)
        }
    }
    /// Daily practice goal (number of questions)
    @Published var dailyGoal: Int {
        didSet { defaults.set(dailyGoal, forKey: dailyGoalKey) }
    }
    /// Number of questions answered today
    @Published var questionsAnsweredToday: Int {
        didSet {
            defaults.set(questionsAnsweredToday, forKey: questionsAnsweredTodayKey)
            defaults.set(PracticeDay.identifier(), forKey: lastPracticeDateKey)
        }
    }
    /// Current streak of perfect sequences
    @Published var currentStreak: Int {
        didSet { defaults.set(currentStreak, forKey: currentStreakKey) }
    }
    /// Whether to use the on-screen keyboard instead of MIDI input
    @Published var useOnScreenKeyboard: Bool {
        didSet { defaults.set(useOnScreenKeyboard, forKey: useOnScreenKeyboardKey) }
    }
    /// Whether keys played on the MIDI keyboard sound through this device's piano, in the background too
    @Published var keyboardPlayThrough: Bool {
        didSet { defaults.set(keyboardPlayThrough, forKey: keyboardPlayThroughKey) }
    }
    /// MIDI output volume (0.0 to 1.0)
    @Published var midiOutputVolume: Double {
        didSet { defaults.set(midiOutputVolume, forKey: midiOutputVolumeKey) }
    }
    /// Whether weakness tracking should match exact settings (BPM, length, etc.) or just key/scale
    @Published var weaknessMatchExactSettings: Bool {
        didSet { defaults.set(weaknessMatchExactSettings, forKey: weaknessMatchExactSettingsKey) }
    }
    /// Whether to play chord accompaniment with jazz melodies
    @Published var chordAccompanimentEnabled: Bool {
        didSet { defaults.set(chordAccompanimentEnabled, forKey: chordAccompanimentEnabledKey) }
    }
    /// Whether chords should loop during user input phase (vs only playing during initial playback)
    @Published var chordLoopDuringInput: Bool {
        didSet { defaults.set(chordLoopDuringInput, forKey: chordLoopDuringInputKey) }
    }
    /// Chord voicing style
    @Published var chordVoicingStyle: ChordVoicingStyle {
        didSet { defaults.set(chordVoicingStyle.rawValue, forKey: chordVoicingStyleKey) }
    }
    /// Whether to show chord symbols on the practice screen
    @Published var showChordSymbols: Bool {
        didSet { defaults.set(showChordSymbols, forKey: showChordSymbolsKey) }
    }
    /// Chord volume as a ratio of melody volume (0.0 to 1.0)
    @Published var chordVolumeRatio: Double {
        didSet { defaults.set(chordVolumeRatio, forKey: chordVolumeRatioKey) }
    }
    @Published var melodyMIDIChannel: Int {
        didSet { defaults.set(melodyMIDIChannel, forKey: melodyMIDIChannelKey) }
    }
    @Published var chordMIDIChannel: Int {
        didSet { defaults.set(chordMIDIChannel, forKey: chordMIDIChannelKey) }
    }
    /// Whether to weight random melody generation toward intervals with high error rates
    @Published var weightIntervalsByErrorRate: Bool {
        didSet { defaults.set(weightIntervalsByErrorRate, forKey: weightIntervalsByErrorRateKey) }
    }
    /// Whether octave matters when matching notes (when false, only pitch class matters)
    @Published var octaveMatters: Bool {
        didSet { defaults.set(octaveMatters, forKey: octaveMattersKey) }
    }
    /// Whether to show note orbs indicating melody progress (when false, shows status text only)
    @Published var showNoteOrbs: Bool {
        didSet { defaults.set(showNoteOrbs, forKey: showNoteOrbsKey) }
    }
    /// Number of questions between mistake re-asks in spaced repetition mode
    @Published var spacedMistakeClearance: Int {
        didSet { defaults.set(spacedMistakeClearance, forKey: spacedMistakeClearanceKey) }
    }
    /// First-guess accuracy the adaptive mode steers toward (0.65–0.95)
    @Published var adaptiveTargetAccuracy: Double {
        didSet { defaults.set(adaptiveTargetAccuracy, forKey: adaptiveTargetAccuracyKey) }
    }
    /// Whether missing one drill variation resets the streaks of its sibling variations
    @Published var adaptiveResetSiblingsOnMiss: Bool {
        didSet { defaults.set(adaptiveResetSiblingsOnMiss, forKey: adaptiveResetSiblingsOnMissKey) }
    }
    /// Lowest and highest notes the Sing drills may ask for (MIDI note numbers)
    @Published var singingRangeLow: Int {
        didSet { defaults.set(singingRangeLow, forKey: Self.singingRangeLowKey) }
    }
    @Published var singingRangeHigh: Int {
        didSet { defaults.set(singingRangeHigh, forKey: Self.singingRangeHighKey) }
    }
    /// Seconds a sung note must stay in the zone before the Sing drill moves on
    @Published var singingHoldSeconds: Double {
        didSet { defaults.set(singingHoldSeconds, forKey: singingHoldSecondsKey) }
    }
    @Published var tunerval: TunervalSettings {
        didSet { defaults.set(try? JSONEncoder().encode(tunerval), forKey: tunervalKey) }
    }
    @Published var lessons: LessonSettings {
        didSet {
            defaults.set(try? JSONEncoder().encode(lessons), forKey: lessonsKey)
            free(lessons.keys, from: \.spotify)
        }
    }
    @Published var spotify: SpotifyKeys {
        didSet {
            defaults.set(try? JSONEncoder().encode(spotify), forKey: spotifyKey)
            free(spotify.keys, from: \.lessons)
            let hotkeys = replayHotkeyNotes.filter { !spotify.keys.contains(Int($0)) }
            if hotkeys != replayHotkeyNotes { replayHotkeyNotes = hotkeys }
        }
    }
    /// True when the app is opened after a multi-day break, suggesting a key change
    /// before the session starts (mid-session key changes tank the score).
    @Published var shouldPromptKeyChange: Bool = false

    private var deviceSettingsCache: [String: DeviceSettings] = [:]
    private var cancellables: Set<AnyCancellable> = []

    private let defaults: UserDefaults
    private let key = "com.sambender.miditrainer.settings"
    private let replayHotkeyNoteKey = "com.sambender.miditrainer.replayHotkeyNote"
    private let replayHotkeyNotesKey = "com.sambender.miditrainer.replayHotkeyNotes"
    private let schedulerModeKey = "com.sambender.miditrainer.schedulerMode"
    private let lastOutputIDKey = "com.sambender.miditrainer.lastOutputID"
    private let lastOutputNameKey = "com.sambender.miditrainer.lastOutputName"
    private let dailyGoalKey = "com.sambender.miditrainer.dailyGoal"
    private let questionsAnsweredTodayKey = "com.sambender.miditrainer.questionsAnsweredToday"
    private let lastPracticeDateKey = "com.sambender.miditrainer.lastPracticeDate"
    private let keyChangePromptHandledDayKey = "com.sambender.miditrainer.keyChangePromptHandledDay"
    private let currentStreakKey = "com.sambender.miditrainer.currentStreak"
    private let useOnScreenKeyboardKey = "com.sambender.miditrainer.useOnScreenKeyboard"
    private let keyboardPlayThroughKey = "com.sambender.miditrainer.keyboardPlayThrough"
    private let midiOutputVolumeKey = "com.sambender.miditrainer.midiOutputVolume"
    private let weaknessMatchExactSettingsKey = "com.sambender.miditrainer.weaknessMatchExactSettings"
    private let chordAccompanimentEnabledKey = "com.sambender.miditrainer.chordAccompanimentEnabled"
    private let chordLoopDuringInputKey = "com.sambender.miditrainer.chordLoopDuringInput"
    private let chordVoicingStyleKey = "com.sambender.miditrainer.chordVoicingStyle"
    private let showChordSymbolsKey = "com.sambender.miditrainer.showChordSymbols"
    private let chordVolumeRatioKey = "com.sambender.miditrainer.chordVolumeRatio"
    private let melodyMIDIChannelKey = "com.sambender.miditrainer.melodyMIDIChannel"
    private let chordMIDIChannelKey = "com.sambender.miditrainer.chordMIDIChannel"
    private let weightIntervalsByErrorRateKey = "com.sambender.miditrainer.weightIntervalsByErrorRate"
    private let octaveMattersKey = "com.sambender.miditrainer.octaveMatters"
    private let showNoteOrbsKey = "com.sambender.miditrainer.showNoteOrbs"
    private let spacedMistakeClearanceKey = "com.sambender.miditrainer.spacedMistakeClearance"
    private let adaptiveTargetAccuracyKey = "com.sambender.miditrainer.adaptiveTargetAccuracy"
    private let adaptiveResetSiblingsOnMissKey = "com.sambender.miditrainer.adaptiveResetSiblingsOnMiss"
    private static let singingRangeLowKey = "com.sambender.miditrainer.singingRangeLow"
    private static let singingRangeHighKey = "com.sambender.miditrainer.singingRangeHigh"
    private static let singingRangeMigratedKey = "com.sambender.miditrainer.singingRangeMigratedToC4"
    private let singingHoldSecondsKey = "com.sambender.miditrainer.singingHoldSeconds"
    private let deviceSettingsKey = "com.sambender.miditrainer.deviceSettings"
    private let tunervalKey = "com.sambender.miditrainer.tunerval"
    private let lessonsKey = "com.sambender.miditrainer.lessons"
    private let spotifyKey = "com.sambender.miditrainer.spotifyKeys"

    private static let keyChangePromptGapDays = 2

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = SettingsStore.load(defaults: defaults, key: key) ?? PracticeSettingsSnapshot()
        if let storedNotes = defaults.object(forKey: replayHotkeyNotesKey) as? [Int] {
            self.replayHotkeyNotes = Set(storedNotes.compactMap { UInt8(exactly: $0) })
        } else if let storedNote = defaults.object(forKey: replayHotkeyNoteKey) as? Int, let note = UInt8(exactly: storedNote) {
            self.replayHotkeyNotes = [note]
        } else {
            self.replayHotkeyNotes = []
        }
        if let modeString = defaults.string(forKey: schedulerModeKey),
           let mode = SchedulerMode(rawValue: modeString) {
            self.schedulerMode = mode
        } else {
            self.schedulerMode = .spacedMistakes
        }
        if let storedID = defaults.object(forKey: lastOutputIDKey) as? Int {
            self.lastSelectedOutputID = MIDIUniqueID(storedID)
        } else {
            self.lastSelectedOutputID = nil
        }
        self.lastSelectedOutputName = defaults.string(forKey: lastOutputNameKey)
        self.dailyGoal = defaults.object(forKey: dailyGoalKey) as? Int ?? 30
        self.currentStreak = defaults.object(forKey: currentStreakKey) as? Int ?? 0
        self.useOnScreenKeyboard = defaults.object(forKey: useOnScreenKeyboardKey) as? Bool ?? false
        self.keyboardPlayThrough = defaults.bool(forKey: keyboardPlayThroughKey)
        self.midiOutputVolume = defaults.object(forKey: midiOutputVolumeKey) as? Double ?? 0.5
        self.weaknessMatchExactSettings = defaults.object(forKey: weaknessMatchExactSettingsKey) as? Bool ?? false
        self.chordAccompanimentEnabled = defaults.object(forKey: chordAccompanimentEnabledKey) as? Bool ?? true
        self.chordLoopDuringInput = defaults.object(forKey: chordLoopDuringInputKey) as? Bool ?? false
        if let styleString = defaults.string(forKey: chordVoicingStyleKey),
           let style = ChordVoicingStyle(rawValue: styleString) {
            self.chordVoicingStyle = style
        } else {
            self.chordVoicingStyle = .shell
        }
        self.showChordSymbols = defaults.object(forKey: showChordSymbolsKey) as? Bool ?? true
        self.chordVolumeRatio = defaults.object(forKey: chordVolumeRatioKey) as? Double ?? 0.5
        self.melodyMIDIChannel = defaults.object(forKey: melodyMIDIChannelKey) as? Int ?? 0
        self.chordMIDIChannel = defaults.object(forKey: chordMIDIChannelKey) as? Int ?? 0
        self.weightIntervalsByErrorRate = defaults.object(forKey: weightIntervalsByErrorRateKey) as? Bool ?? false
        self.octaveMatters = defaults.object(forKey: octaveMattersKey) as? Bool ?? true
        self.showNoteOrbs = defaults.object(forKey: showNoteOrbsKey) as? Bool ?? true
        self.spacedMistakeClearance = defaults.object(forKey: spacedMistakeClearanceKey) as? Int ?? 3
        self.adaptiveTargetAccuracy = defaults.object(forKey: adaptiveTargetAccuracyKey) as? Double ?? 0.70
        self.adaptiveResetSiblingsOnMiss = defaults.object(forKey: adaptiveResetSiblingsOnMissKey) as? Bool ?? false
        Self.migrateOldSingingRangeDefault(defaults)
        self.singingRangeLow = defaults.object(forKey: Self.singingRangeLowKey) as? Int ?? 45
        self.singingRangeHigh = defaults.object(forKey: Self.singingRangeHighKey) as? Int ?? 60
        self.singingHoldSeconds = defaults.object(forKey: singingHoldSecondsKey) as? Double ?? 1.0
        self.tunerval = defaults.data(forKey: tunervalKey)
            .flatMap { try? JSONDecoder().decode(TunervalSettings.self, from: $0) } ?? TunervalSettings()
        self.lessons = defaults.data(forKey: lessonsKey)
            .flatMap { try? JSONDecoder().decode(LessonSettings.self, from: $0) } ?? LessonSettings()
        self.spotify = defaults.data(forKey: spotifyKey)
            .flatMap { try? JSONDecoder().decode(SpotifyKeys.self, from: $0) } ?? SpotifyKeys()

        if let data = defaults.data(forKey: deviceSettingsKey),
           let decoded = try? JSONDecoder().decode([String: DeviceSettings].self, from: data) {
            self.deviceSettingsCache = decoded
        }

        // Check if it's a new day and reset daily count if needed
        if defaults.string(forKey: lastPracticeDateKey) == PracticeDay.identifier() {
            self.questionsAnsweredToday = defaults.object(forKey: questionsAnsweredTodayKey) as? Int ?? 0
        } else {
            self.questionsAnsweredToday = 0
        }
        self.shouldPromptKeyChange = shouldRaiseKeyChangePrompt()

        NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.checkForDayRollover() }
            .store(in: &cancellables)
    }

    /// The range used to default to A2–A3. It is only stored once a stepper moves, so a stored
    /// A2–A3 means it was set by hand; it still moves to the new A2–C4 default once.
    private static func migrateOldSingingRangeDefault(_ defaults: UserDefaults) {
        guard !defaults.bool(forKey: singingRangeMigratedKey) else { return }
        defaults.set(true, forKey: singingRangeMigratedKey)
        if defaults.object(forKey: singingRangeLowKey) as? Int == 45, defaults.object(forKey: singingRangeHighKey) as? Int == 57 {
            defaults.set(60, forKey: singingRangeHighKey)
        }
    }

    /// One key does one job in the whole app: a key just given a job is taken from any other job that had it.
    private func free<Jobs: KeyJobs & Equatable>(_ taken: Set<Int>, from jobs: ReferenceWritableKeyPath<SettingsStore, Jobs>) {
        let freed = self[keyPath: jobs].yielding(taken)
        if freed != self[keyPath: jobs] { self[keyPath: jobs] = freed }
    }

    var singingRange: ClosedRange<Int> {
        singingRangeLow...max(singingRangeLow, singingRangeHigh)
    }

    func incrementQuestionsAnswered() {
        checkForDayRollover()
        questionsAnsweredToday += 1
    }

    /// Whole practice days since the app was last used (nil before the first practice).
    private func daysSinceLastUse() -> Int? {
        guard let stored = defaults.string(forKey: lastPracticeDateKey) else { return nil }
        return PracticeDay.daysBetween(stored, PracticeDay.identifier())
    }

    /// Resets daily stats when the practice day (4am boundary) has changed
    /// since last practice, and raises the key-change prompt after a multi-day
    /// break. Runs on foreground, per answered question, and via
    /// NSCalendarDayChanged (a no-op at midnight since the practice day is
    /// unchanged until 4am).
    func checkForDayRollover() {
        guard let days = daysSinceLastUse(), days > 0 else { return }
        if shouldRaiseKeyChangePrompt() {
            shouldPromptKeyChange = true
        }
        questionsAnsweredToday = 0
    }

    /// The prompt is raised at most once per practice day: dismissing it stamps
    /// the day, so re-checks (per question, per foreground) can't re-raise a
    /// prompt the user already answered.
    private func shouldRaiseKeyChangePrompt() -> Bool {
        guard let days = daysSinceLastUse(), days >= Self.keyChangePromptGapDays else { return false }
        return defaults.string(forKey: keyChangePromptHandledDayKey) != PracticeDay.identifier()
    }

    /// Switches practice to a random key different from the current one.
    @discardableResult
    func shuffleKey() -> Key {
        if let root = NoteName.allCases.filter({ $0 != settings.key.root }).randomElement() {
            settings.key = Key(root: root)
        }
        return settings.key
    }

    func dismissKeyChangePrompt() {
        defaults.set(PracticeDay.identifier(), forKey: keyChangePromptHandledDayKey)
        shouldPromptKeyChange = false
    }

    func incrementStreak() {
        currentStreak += 1
    }

    func resetStreak() {
        currentStreak = 0
    }

    func resetDailyStats() {
        questionsAnsweredToday = 0
        currentStreak = 0
    }

    func update(_ newSettings: PracticeSettingsSnapshot) {
        settings = newSettings
    }

    private func save(_ settings: PracticeSettingsSnapshot) {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(settings) {
            defaults.set(data, forKey: key)
        }
    }

    private static func load(defaults: UserDefaults, key: String) -> PracticeSettingsSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(PracticeSettingsSnapshot.self, from: data)
    }

    func deviceSettings(for deviceName: String) -> DeviceSettings {
        deviceSettingsCache[deviceName] ?? DeviceSettings()
    }

    func setDeviceSettings(_ settings: DeviceSettings, for deviceName: String) {
        deviceSettingsCache[deviceName] = settings
        if let data = try? JSONEncoder().encode(deviceSettingsCache) {
            defaults.set(data, forKey: deviceSettingsKey)
        }
    }
}
