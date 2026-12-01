import Foundation

nonisolated enum LessonTime {
    static func clock(_ seconds: Double) -> String {
        let whole = Int(max(seconds, 0))
        let (hours, minutes, rest) = (whole / 3600, whole / 60 % 60, String(format: "%02d", whole % 60))
        return hours > 0 ? "\(hours):" + String(format: "%02d", minutes) + ":\(rest)" : "\(whole / 60):\(rest)"
    }

    /// Whole minutes, for the time a lesson was open.
    static func minutes(_ seconds: Double) -> String {
        "\(Int((max(seconds, 0) / 60).rounded())) min"
    }
}
