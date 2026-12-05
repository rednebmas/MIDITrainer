import Combine
import Foundation

/// The click for lessons: over MIDI to the keyboard, or from this device's speaker when he chose that or no
/// keyboard is there to sound it. It plays for a section, and by itself from the metronome panel.
final class LessonMetronome: ObservableObject, SectionClick {
    @Published private(set) var isFreeRunning = false
    @Published private(set) var outputName: String?

    private let engine = Metronome()
    private let midiService: MIDIService
    private let settingsStore: SettingsStore
    private let owner: String
    private lazy var speaker = SpeakerClickSink(owner: owner)
    /// The click that is sounding, and how to lay it again when a setting changes.
    private(set) var playing: (track: ClickTrack, laid: (MetronomeSettings) -> ClickTrack)?
    private var subscriptions: Set<AnyCancellable> = []

    init(midiService: MIDIService, settingsStore: SettingsStore, owner: String = "lesson page") {
        self.midiService = midiService
        self.settingsStore = settingsStore
        self.owner = owner
        midiService.selectedOutputPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.outputName = $0?.name }
            .store(in: &subscriptions)
        settingsStore.$lessons
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.settingsChanged() }
            .store(in: &subscriptions)
    }

    var settings: MetronomeSettings { settingsStore.lessons.metronome }
    var soundsOverMIDI: Bool { settings.sound == .midi && outputName != nil }
    /// How long before a run's first click the metronome must be started.
    var lead: TimeInterval { sink.lead + 0.1 }

    func play(_ loop: LessonLoop) {
        isFreeRunning = false
        start { ClickTrack(loop: loop, settings: $0) }
    }

    func retime(_ loop: LessonLoop) {
        carryOn { ClickTrack(loop: loop, settings: $0) }
    }

    /// Starts or stops the click by itself. `grid` is asked again whenever the click is retuned.
    func toggleFreeRunning(grid: @escaping () -> (tempo: Int, beats: Int)) {
        guard !isFreeRunning else { return stop() }
        let start = HostClock.now() + lead
        isFreeRunning = true
        self.start { ClickTrack(freeRunningFrom: start, tempo: grid().tempo, beatsPerBar: grid().beats, settings: $0) }
    }

    /// The tempo or bar of a click running by itself has changed.
    func retune() {
        if isFreeRunning { settingsChanged() }
    }

    func stop() {
        if playing != nil { AudioLog.shared.note("click stopped for \(owner)") }
        playing = nil
        isFreeRunning = false
        engine.stop()
    }

    private var sink: ClickSink {
        #if DEBUG
        if LessonDemo.mutesClick { return SilentClickSink() }
        #endif
        guard soundsOverMIDI else { return speaker }
        return MIDIClickSink(
            midiService: midiService, settings: settingsStore.lessons,
            channel: settingsStore.melodyMIDIChannel, volume: settingsStore.midiOutputVolume
        )
    }

    private func start(_ laid: @escaping (MetronomeSettings) -> ClickTrack) {
        sound(laid(settings), laid: laid, keepingTime: false)
    }

    /// A beat silenced, a sound changed or another tempo while the click runs takes effect on the beat the
    /// click is on: a new tempo only brings the clicks after it closer together or puts them further apart.
    private func settingsChanged() {
        if let playing { carryOn(playing.laid) }
    }

    private func carryOn(_ laid: @escaping (MetronomeSettings) -> ClickTrack) {
        guard let playing else { return }
        sound(laid(settings).keepingPlace(of: playing.track, at: HostClock.now()), laid: laid, keepingTime: true)
    }

    private func sound(_ track: ClickTrack, laid: @escaping (MetronomeSettings) -> ClickTrack, keepingTime: Bool) {
        playing = (track, laid)
        let sink = self.sink
        let how = isFreeRunning ? "by itself" : "for a section"
        AudioLog.shared.note("click \(keepingTime ? "changed" : "started") \(how) for \(owner) through \(type(of: sink)): \(track)")
        sink.wake()
        engine.start(track, through: sink, keepingTime: keepingTime)
    }
}

#if DEBUG
/// A click nobody hears, for running a lesson on the real iPad without waking the house.
nonisolated final class SilentClickSink: TrackSink {
    let lead = 0.0
    func play(_ click: MetronomeClick) {}
    func silence() {}
}
#endif
