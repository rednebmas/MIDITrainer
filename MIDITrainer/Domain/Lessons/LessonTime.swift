import Foundation

nonisolated enum LessonTime {
    /// Time spent across stretches that may overlap (a step's timer running while its music plays), counted once.
    static func total(_ stretches: [(start: Date, seconds: Double)]) -> Double {
        var total = 0.0
        var coveredTo = Date.distantPast
        for stretch in stretches.sorted(by: { $0.start < $1.start }) {
            let end = stretch.start.addingTimeInterval(stretch.seconds)
            guard end > coveredTo else { continue }
            total += end.timeIntervalSince(max(stretch.start, coveredTo))
            coveredTo = end
        }
        return total
    }

    static func clock(_ seconds: Double) -> String {
        let whole = Int(max(seconds, 0))
        return "\(whole / 60):" + String(format: "%02d", whole % 60)
    }
}
