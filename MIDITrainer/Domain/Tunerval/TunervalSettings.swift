import Foundation

nonisolated enum TunervalSound: String, Codable, Sendable {
    case sine
    case midi
}

nonisolated struct TunervalSettings: Codable, Equatable, Sendable {
    static let intervalChoices = [0] + Array(1...12) + Array(1...12).map { -$0 }
    static let noteLimits = 36...96

    var intervals: Set<Int> = [0, 2]
    var lowestNote = 69
    var highestNote = 81
    var noteSeconds = 0.65
    var noteVariationSeconds = 0.3
    var speaksIntervals = true
    var dailyGoal = 25
    var sound = TunervalSound.sine
    var pitchBendRange = 2

    var noteRange: ClosedRange<Int> { lowestNote...max(lowestNote, highestNote) }
    var sortedIntervals: [Int] { Self.intervalChoices.filter(intervals.contains) }
}
