#if DEBUG
import CoreMIDI
import Foundation

/// A keyboard that plays itself, for checking capture and play-through in the Simulator, which has no Bluetooth
/// and can't see the Mac's MIDI devices. Launch with `MIDI_CAPTURE_DEMO=1`: a virtual CoreMIDI source inside the
/// app plays a scale, once with the keys alone and once under the sustain pedal, and the loudest piano output
/// heard is written to Documents/capture-demo.json.
final class CaptureDemo {
    struct Report: Codable, Equatable {
        var notesPlayed = 0
        var peakWhilePlaying: Float = 0
        var peakAfterRelease: Float = 0
    }

    static let keyboardName = "Demo Keyboard"
    private static let scale: [UInt8] = [36, 60, 62, 64, 65, 67, 69, 71, 72, 96]

    private let keyboard: CoreMIDIAdapter
    private let piano: PianoSamplePlayer
    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()

    static func ifRequested(keyboard: CoreMIDIAdapter) -> CaptureDemo? {
        guard ProcessInfo.processInfo.environment["MIDI_CAPTURE_DEMO"] != nil else { return nil }
        let demo = CaptureDemo(keyboard: keyboard)
        Task {
            try? await Task.sleep(for: .seconds(3))
            let report = await demo.run()
            try? JSONEncoder().encode(report).write(to: URL.documentsDirectory.appending(path: "capture-demo.json"))
        }
        return demo
    }

    init(keyboard: CoreMIDIAdapter, piano: PianoSamplePlayer = .shared) {
        self.keyboard = keyboard
        self.piano = piano
        MIDIClientCreate("CaptureDemo" as CFString, nil, nil, &client)
        MIDISourceCreate(client, Self.keyboardName as CFString, &source)
    }

    deinit {
        MIDIClientDispose(client)
    }

    func run() async -> Report {
        var report = Report()
        let loudest = PeakMeter()
        piano.observeOutputPeak { loudest.hear($0) }
        keyboard.start()
        if let input = keyboard.availableInputs.first(where: { $0.name == Self.keyboardName }) { keyboard.connectInput(input) }
        for usesPedal in [false, true] {
            if usesPedal { await send([0xB0, 64, 127], thenWait: 0.05) }
            for note in Self.scale {
                await send([0x90, note, 90], thenWait: 0.25)
                await send([0x80, note, 0], thenWait: 0.05)
                report.notesPlayed += 1
            }
            if usesPedal { await send([0xB0, 64, 0], thenWait: 0.05) }
        }
        report.peakWhilePlaying = loudest.reset()
        try? await Task.sleep(for: .seconds(1))
        _ = loudest.reset()
        try? await Task.sleep(for: .seconds(0.5))
        report.peakAfterRelease = loudest.reset()
        return report
    }

    private func send(_ bytes: [UInt8], thenWait seconds: Double) async {
        var packets = MIDIPacketList()
        let packet = MIDIPacketListInit(&packets)
        MIDIPacketListAdd(&packets, 1024, packet, mach_absolute_time(), bytes.count, bytes)
        MIDIReceived(source, &packets)
        try? await Task.sleep(for: .seconds(seconds))
    }
}

/// The loudest sample heard since the last reset; written on the audio thread, read on the main one.
nonisolated final class PeakMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var peak: Float = 0

    func hear(_ level: Float) {
        lock.withLock { peak = max(peak, level) }
    }

    func reset() -> Float {
        lock.withLock {
            defer { peak = 0 }
            return peak
        }
    }
}
#endif
