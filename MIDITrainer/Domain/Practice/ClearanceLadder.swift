import Foundation

/// The spaced-repetition clearance ladder shared by all schedulers:
/// a pass widens the re-ask gap by one clearance unit, a fail steps it
/// back one unit (floored at the base unit).
nonisolated enum ClearanceLadder {
    static func passed(current: Int, unit: Int) -> Int {
        current + unit
    }

    static func failed(current: Int, unit: Int) -> Int {
        max(unit, current - unit)
    }
}
