import Foundation

nonisolated enum NoteName: Int, CaseIterable, Equatable, Codable {
    case c = 0
    case cSharp = 1
    case d = 2
    case dSharp = 3
    case e = 4
    case f = 5
    case fSharp = 6
    case g = 7
    case gSharp = 8
    case a = 9
    case aSharp = 10
    case b = 11

    var displayName: String {
        switch self {
        case .c: return "C"
        case .cSharp: return "C#"
        case .d: return "D"
        case .dSharp: return "D#"
        case .e: return "E"
        case .f: return "F"
        case .fSharp: return "F#"
        case .g: return "G"
        case .gSharp: return "G#"
        case .a: return "A"
        case .aSharp: return "A#"
        case .b: return "B"
        }
    }

    /// Scientific pitch label for a MIDI note, e.g. 69 is "A4".
    static func label(midiNote: Int) -> String {
        let name = NoteName(rawValue: ((midiNote % 12) + 12) % 12)?.displayName ?? "?"
        return "\(name)\(midiNote / 12 - 1)"
    }
}

nonisolated struct Key: Equatable, Codable {
    let root: NoteName

    /// The tonic an octave's notes are counted up from: the one nearest that octave's C, so the
    /// same octaves cover about the same part of the keyboard in every key.
    func tonic(octave: Int) -> Int {
        let aboveC = root.rawValue
        return (octave + 1) * 12 + (aboveC > NoteName.fSharp.rawValue ? aboveC - 12 : aboveC)
    }

    func octave(ofTonic midiNote: Int) -> Int {
        (midiNote - tonic(octave: 0)) / 12
    }
}

nonisolated enum ScaleType: String, CaseIterable, Equatable, Codable {
    case major
    case naturalMinor
    case dorian
    case mixolydian

    var storageKey: String {
        switch self {
        case .major: return "major"
        case .naturalMinor: return "naturalMinor"
        case .dorian: return "dorian"
        case .mixolydian: return "mixolydian"
        }
    }

    init?(storageKey: String) {
        switch storageKey {
        case "major": self = .major
        case "naturalMinor": self = .naturalMinor
        case "dorian": self = .dorian
        case "mixolydian": self = .mixolydian
        default: return nil
        }
    }

    var semitoneOffsets: [Int] {
        switch self {
        case .major:
            return [0, 2, 4, 5, 7, 9, 11]
        case .naturalMinor:
            return [0, 2, 3, 5, 7, 8, 10]
        case .dorian:
            return [0, 2, 3, 5, 7, 9, 10]
        case .mixolydian:
            return [0, 2, 4, 5, 7, 9, 10]
        }
    }
}

nonisolated enum ScaleDegree: Int, CaseIterable, Hashable, Codable {
    case i = 1
    case ii = 2
    case iii = 3
    case iv = 4
    case v = 5
    case vi = 6
    case vii = 7
    case viii = 8  // Octave above root

    /// Moves this degree by `steps` within the 7-tone diatonic scale (i...vii),
    /// carrying into adjacent octaves at the boundaries. Returns nil for the
    /// octave degree (viii), which has no place in the 7-tone cycle.
    func shifted(by steps: Int, octave: Int) -> (degree: ScaleDegree, octave: Int)? {
        guard self != .viii else { return nil }
        let absolute = octave * 7 + (rawValue - 1) + steps
        let index = ((absolute % 7) + 7) % 7
        guard let degree = ScaleDegree(rawValue: index + 1) else { return nil }
        return (degree, (absolute - index) / 7)
    }
}

nonisolated struct Scale: Equatable {
    let key: Key
    let type: ScaleType

    func semitoneOffset(for degree: ScaleDegree) -> Int? {
        // The octave (viii) is always 12 semitones above root
        if degree == .viii { return 12 }
        guard let index = ScaleDegree.allCases.firstIndex(of: degree) else { return nil }
        return type.semitoneOffsets[index]
    }

    func midiNoteNumber(for degree: ScaleDegree, octave: Int) -> UInt8? {
        guard let offset = semitoneOffset(for: degree) else { return nil }
        let midiNumber = key.tonic(octave: octave) + offset
        guard (0...127).contains(midiNumber) else { return nil }
        return UInt8(midiNumber)
    }
}

/// Notes with a real piano sample (E2 to C6); others would play the nearest sample at the wrong pitch.
nonisolated enum PianoSamples {
    static let notes = 40...84
}

nonisolated struct Interval: Equatable {
    let semitones: Int
}
