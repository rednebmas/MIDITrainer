import AVFoundation
import Combine
import Network
import UIKit

/// Records everything played on any MIDI keyboard, in the foreground and the background, and sends finished
/// sessions to Memory Flash. Always on: it has no switch and shows nothing.
final class MIDICapture {
    private let store: CaptureStore
    private let journal: CaptureJournal
    private let uploader: CaptureUploader
    private let audio: BackgroundAudioKeeper
    private let network = NWPathMonitor()
    private var coreMIDI: CoreMIDITap?
    private var subscriptions: Set<AnyCancellable> = []
    private var linkPackets: AnyCancellable?
    private var quietCheck: Timer?

    init(following bluetooth: BluetoothMIDIConnector, store: CaptureStore = .live) {
        let inBackground = UIApplication.shared.applicationState == .background
        let uploader = CaptureUploader(store: store)
        try? store.prepare()
        store.adoptOrphans()
        self.store = store
        self.uploader = uploader
        audio = BackgroundAudioKeeper(startsInBackground: inBackground)
        journal = CaptureJournal(store: store, context: Self.context(inBackground: inBackground)) { _ in
            Task { @MainActor in await Self.upload(with: uploader) }
        }
        listen(to: bluetooth)
        observeLifecycle()
        retryUploads()
    }

    private static func context(inBackground: Bool) -> [String: String] {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = bundle.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String ?? "?"
        return [
            "device": UIDevice.current.name,
            "app": "\(version) (\(build))",
            "ticksNumer": String(timebase.numer),
            "ticksDenom": String(timebase.denom),
            "appState": inBackground ? "background" : "foreground",
            "link": ""
        ]
    }

    private func listen(to bluetooth: BluetoothMIDIConnector) {
        coreMIDI = CoreMIDITap(
            onPacket: { [weak self, journal] record in
                journal.midi(record)
                DispatchQueue.main.async { self?.audio.keyboardPlayed() }
            },
            onSetupChange: { [journal] in journal.marker("midiSetupChanged") }
        )
        bluetooth.$link
            .removeDuplicates { $0 === $1 }
            .dropFirst()
            .sink { [weak self] in self?.follow($0) }
            .store(in: &subscriptions)
    }

    private func follow(_ link: BluetoothMIDILink?) {
        let name = link?.endpoint.name ?? ""
        journal.marker(link == nil ? "bluetoothLinkDisconnected" : "bluetoothLinkConnected", info: link.map { ["name": $0.endpoint.name] })
        journal.note("link", is: name)
        linkPackets = link?.packets.sink { [weak self] packet in
            self?.audio.keyboardPlayed()
            self?.journal.midi(.midi(source: name, transport: .bluetooth, host: mach_absolute_time(), bytes: packet))
        }
    }

    private func observeLifecycle() {
        mark(UIApplication.didEnterBackgroundNotification, as: "enteredBackground") { $0.moved(toBackground: true) }
        mark(UIApplication.willEnterForegroundNotification, as: "enteredForeground") { $0.moved(toBackground: false) }
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [journal] in journal.marker(Self.interruptionMarker(for: $0)) }
            .store(in: &subscriptions)
        audio.onChange = { [journal] isRunning in
            journal.marker(isRunning ? "backgroundAudioStarted" : "backgroundAudioStopped")
        }
        quietCheck = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.audio.apply() }
        }
    }

    private func mark(_ notification: Notification.Name, as marker: String, then react: @escaping (MIDICapture) -> Void) {
        NotificationCenter.default.publisher(for: notification)
            .sink { [weak self] _ in
                guard let self else { return }
                journal.marker(marker)
                react(self)
            }
            .store(in: &subscriptions)
    }

    private func moved(toBackground inBackground: Bool) {
        journal.note("appState", is: inBackground ? "background" : "foreground")
        audio.moved(toBackground: inBackground)
        if !inBackground { Task { await Self.upload(with: uploader) } }
    }

    private static func interruptionMarker(for notification: Notification) -> String {
        let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        return raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .ended ? "audioInterruptionEnded" : "audioInterruptionBegan"
    }

    /// Sessions wait on the device while Memory Flash can't be reached; a connection coming back is the cue to try again.
    private func retryUploads() {
        network.pathUpdateHandler = { [uploader] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in await Self.upload(with: uploader) }
        }
        network.start(queue: .main)
    }

    private static func upload(with uploader: CaptureUploader) async {
        let assertion = UIApplication.shared.beginBackgroundTask()
        await uploader.uploadPending()
        UIApplication.shared.endBackgroundTask(assertion)
    }
}
