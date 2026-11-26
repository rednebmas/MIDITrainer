import Foundation

nonisolated enum TunervalAnswer: String, CaseIterable, Sendable {
    case sharp
    case inTune
    case flat

    var centsSign: Double {
        switch self {
        case .sharp: return 1
        case .inTune: return 0
        case .flat: return -1
        }
    }

    var displayName: String {
        switch self {
        case .sharp: return "sharp"
        case .inTune: return "in tune"
        case .flat: return "flat"
        }
    }
}
