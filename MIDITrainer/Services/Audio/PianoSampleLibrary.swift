import AVFoundation

/// The recorded piano notes, and how to sound any MIDI note from them: a note with no recording of its own
/// plays the nearest one faster or slower.
struct PianoSampleLibrary {
    struct Sound {
        let buffer: AVAudioPCMBuffer
        let rate: Float
    }

    private static let noteNames = ["C", "Cs", "D", "Ds", "E", "F", "Fs", "G", "Gs", "A", "As", "B"]

    private let buffers: [Int: AVAudioPCMBuffer]

    init(bundle: Bundle = .main) {
        let loaded = PianoSamples.notes.compactMap { note in Self.load(note, from: bundle).map { (note, $0) } }
        buffers = Dictionary(uniqueKeysWithValues: loaded)
        print("Loaded \(buffers.count) piano samples")
    }

    func sound(for midiNote: UInt8) -> Sound? {
        let note = Int(midiNote)
        guard let nearest = buffers.keys.min(by: { abs($0 - note) < abs($1 - note) }), let buffer = buffers[nearest] else { return nil }
        return Sound(buffer: buffer, rate: Self.rate(from: nearest, to: note))
    }

    nonisolated static func rate(from recorded: Int, to wanted: Int) -> Float {
        pow(2, Float(wanted - recorded) / 12)
    }

    private static func load(_ midiNote: Int, from bundle: Bundle) -> AVAudioPCMBuffer? {
        let name = "Piano.ff.\(noteNames[midiNote % 12])\(midiNote / 12 - 1)"
        guard let url = bundle.url(forResource: name, withExtension: "mp3"),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return nil }
        return buffer
    }
}
