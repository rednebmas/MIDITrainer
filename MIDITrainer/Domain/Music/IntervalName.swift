import Foundation

nonisolated enum IntervalName {
    private static let names = [
        "U", "m2", "M2", "m3", "M3", "P4", "TT", "P5", "m6", "M6", "m7", "M7", "8ve",
    ]
    private static let fullNames = [
        "unison", "minor 2nd", "major 2nd", "minor 3rd", "major 3rd", "perfect 4th", "tritone",
        "perfect 5th", "minor 6th", "major 6th", "minor 7th", "major 7th", "octave",
    ]

    static func label(semitones: Int) -> String {
        let magnitude = abs(semitones)
        let arrow = semitones > 0 ? "↑" : (semitones < 0 ? "↓" : "")
        let name = magnitude < names.count ? names[magnitude] : "\(magnitude)st"
        return arrow + name
    }

    static func fullName(semitones: Int) -> String {
        let magnitude = abs(semitones)
        return magnitude < fullNames.count ? fullNames[magnitude] : "\(magnitude) semitones"
    }

    /// "Major 2nd": the full name with only its first letter capitalized.
    static func title(semitones: Int) -> String {
        let name = fullName(semitones: semitones)
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    static func direction(semitones: Int) -> String {
        semitones > 0 ? "ascending" : (semitones < 0 ? "descending" : "")
    }
}
