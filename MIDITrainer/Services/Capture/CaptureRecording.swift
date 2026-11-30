import Foundation
import UIKit

/// Recording while it is switched on: the CoreMIDI tap and the journal the session files are written through.
/// It exists only for an account that may record; letting go of it ends the open session and stops the tap.
final class CaptureRecording {
    private let journal: CaptureJournal
    private var coreMIDI: CoreMIDITap?

    /// `onPlayed` is called on the main thread for each CoreMIDI packet; `onFinished` on the journal's queue.
    init(store: CaptureStore, inBackground: Bool, link: String, onPlayed: @escaping @MainActor () -> Void, onFinished: @escaping @Sendable (URL) -> Void) {
        let journal = CaptureJournal(store: store, context: Self.context(inBackground: inBackground, link: link), onFinished: onFinished)
        self.journal = journal
        coreMIDI = CoreMIDITap(
            onPacket: { record in
                journal.midi(record)
                DispatchQueue.main.async(execute: onPlayed)
            },
            onSetupChange: { journal.marker("midiSetupChanged") }
        )
    }

    func bluetoothPacket(_ packet: [UInt8], from source: String) {
        journal.midi(.midi(source: source, transport: .bluetooth, host: mach_absolute_time(), bytes: packet))
    }

    func marker(_ name: String, info: [String: String]? = nil) {
        journal.marker(name, info: info)
    }

    func note(_ key: String, is value: String) {
        journal.note(key, is: value)
    }

    func stop() {
        coreMIDI = nil
        journal.finish(reason: "stopped")
    }

    private static func context(inBackground: Bool, link: String) -> [String: String] {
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
            "link": link
        ]
    }
}
