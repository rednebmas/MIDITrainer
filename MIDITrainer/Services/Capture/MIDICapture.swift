import AVFoundation
import Combine
import Network
import UIKit

/// Records everything played on any MIDI keyboard and sends finished sessions to Memory Flash, but only for an
/// account Memory Flash says may record (`CapturePermission`). For everyone else nothing is recorded, kept or sent.
/// It also keeps the app awake in the background while the keyboard is in use, for recording and for play-through.
final class MIDICapture {
    private let store: CaptureStore
    private let permission: CapturePermission
    private let uploader: CaptureUploader
    private let audio: BackgroundAudioKeeper
    private let network = NWPathMonitor()
    private var recording: CaptureRecording?
    private var songs: SpotifySongWatch?
    private var isPlayingThrough = false
    private var inBackground: Bool
    private var linkName = ""
    private var subscriptions: Set<AnyCancellable> = []
    private var linkPackets: AnyCancellable?
    private var quietCheck: Timer?

    init(keyboard: CoreMIDIAdapter, bluetooth: BluetoothMIDIConnector, settings: SettingsStore, cards: CardsModel,
         store: CaptureStore = .live, permission: CapturePermission = CapturePermission(),
         server: RecordingRemote = MemoryFlashRecordingRemote()) {
        inBackground = UIApplication.shared.applicationState == .background
        try? store.prepare()
        store.adoptOrphans()
        self.store = store
        self.permission = permission
        uploader = CaptureUploader(store: store, remote: server)
        audio = BackgroundAudioKeeper(startsInBackground: inBackground)
        permission.onVerdict = { [weak self] in self?.obey($0) }
        if permission.isAllowed { startRecording() }
        listen(to: keyboard, bluetooth, settings)
        observeLifecycle()
        askAgain(whenever: cards)
    }

    isolated deinit {
        quietCheck?.invalidate()
        network.cancel()
    }

    /// Each press of a Spotify key is written beside the notes with what came of it, so the piano coach can tell
    /// when the record went back to its start. Like the notes, it is kept only for an account that records.
    func mark(pressesOf spotify: SpotifyRemote) {
        spotify.$last.compactMap { $0 }
            .sink { [weak self] in self?.recording?.marker("spotifyKey", info: $0.captureInfo) }
            .store(in: &subscriptions)
    }

    /// While he plays, what is on Spotify is asked and written beside the notes, so the piano coach knows which
    /// song he played along to and where in it. Spotify is asked only by a key that is being recorded.
    func mark(songsOf watch: SpotifySongWatch) {
        songs = watch
        watch.$last.compactMap { $0 }
            .sink { [weak self] in self?.recording?.marker("spotifySong", info: $0.captureInfo) }
            .store(in: &subscriptions)
    }

    private func keyRecorded() {
        audio.keyboardPlayed()
        Task { [songs] in await songs?.keyboardPlayed() }
    }

    private func obey(_ verdict: CapturePermission.Verdict) {
        switch verdict {
        case .allowed:
            startRecording()
            upload()
        case .signedOut:
            stopRecording()
        case .refused:
            stopRecording()
            store.removeAll()
        }
    }

    private func startRecording() {
        guard recording == nil else { return }
        recording = CaptureRecording(
            store: store, inBackground: inBackground, link: linkName,
            onPlayed: { [weak self] in self?.keyRecorded() },
            onFinished: { [weak self] _ in DispatchQueue.main.async { self?.upload() } }
        )
        updateReasonToStayAwake()
    }

    private func stopRecording() {
        recording?.stop()
        recording = nil
        updateReasonToStayAwake()
    }

    private func updateReasonToStayAwake() {
        audio.setNeeded(recording != nil || isPlayingThrough)
    }

    private func listen(to keyboard: CoreMIDIAdapter, _ bluetooth: BluetoothMIDIConnector, _ settings: SettingsStore) {
        bluetooth.$link
            .removeDuplicates { $0 === $1 }
            .dropFirst()
            .sink { [weak self] in self?.follow($0) }
            .store(in: &subscriptions)
        keyboard.playedNotes.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.audio.keyboardPlayed() }
            .store(in: &subscriptions)
        settings.$keyboardPlayThrough
            .sink { [weak self] isOn in
                self?.isPlayingThrough = isOn
                self?.updateReasonToStayAwake()
            }
            .store(in: &subscriptions)
    }

    private func follow(_ link: BluetoothMIDILink?) {
        linkName = link?.endpoint.name ?? ""
        recording?.marker(link == nil ? "bluetoothLinkDisconnected" : "bluetoothLinkConnected", info: link.map { ["name": $0.endpoint.name] })
        recording?.note("link", is: linkName)
        linkPackets = link?.packets.sink { [weak self] packet in
            guard let self else { return }
            audio.keyboardPlayed()
            recording?.bluetoothPacket(packet, from: linkName)
        }
    }

    private func observeLifecycle() {
        mark(UIApplication.didEnterBackgroundNotification, as: "enteredBackground") { $0.moved(toBackground: true) }
        mark(UIApplication.willEnterForegroundNotification, as: "enteredForeground") { $0.moved(toBackground: false) }
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] in
                self?.recording?.marker(AudioInterruption($0).hasEnded ? "audioInterruptionEnded" : "audioInterruptionBegan")
            }
            .store(in: &subscriptions)
        audio.onChange = { [weak self] isRunning in
            self?.recording?.marker(isRunning ? "backgroundAudioStarted" : "backgroundAudioStopped")
        }
        quietCheck = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.audio.apply() }
        }
    }

    private func mark(_ notification: Notification.Name, as marker: String, then react: @escaping (MIDICapture) -> Void) {
        NotificationCenter.default.publisher(for: notification)
            .sink { [weak self] _ in
                guard let self else { return }
                recording?.marker(marker)
                react(self)
            }
            .store(in: &subscriptions)
    }

    private func moved(toBackground: Bool) {
        inBackground = toBackground
        recording?.note("appState", is: toBackground ? "background" : "foreground")
        audio.moved(toBackground: toBackground)
        if !toBackground { askPermission() }
    }

    /// The answer can change when the account does, and it can only be fetched while Memory Flash is reachable:
    /// ask at launch, on signing in or out, on returning to the foreground, and when the network comes back.
    private func askAgain(whenever cards: CardsModel) {
        cards.$session
            .removeDuplicates()
            .filter { $0 != .checking }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.askPermission() }
            .store(in: &subscriptions)
        network.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.async { self?.askPermission() }
        }
        network.start(queue: .main)
    }

    /// Every "allowed" answer is followed by an upload attempt, so this is also what retries waiting sessions.
    private func askPermission() {
        Task { [permission] in await permission.refresh() }
    }

    private func upload() {
        guard permission.isAllowed else { return }
        Task { [uploader] in
            let assertion = UIApplication.shared.beginBackgroundTask()
            await uploader.uploadPending()
            UIApplication.shared.endBackgroundTask(assertion)
        }
    }
}
