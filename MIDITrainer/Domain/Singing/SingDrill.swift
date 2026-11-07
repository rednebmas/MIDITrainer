import Foundation

nonisolated enum SingDrill: String, CaseIterable, Identifiable, Sendable {
    case held
    case scale
    case jumps
    case fromMemory

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .held: return "Held notes"
        case .scale: return "Scales"
        case .jumps: return "Jumps"
        case .fromMemory: return "From memory"
        }
    }
}

/// When the reference sounds relative to grading. Through a speaker the piano leaks into
/// the mic, so it must stop before listening starts; headphones can keep it sounding.
nonisolated struct SingTrialPlan: Equatable {
    static let referenceSeconds = 1.5
    static let headphoneLeadInSeconds = 0.5
    static let speakerTailSeconds = 0.15
    static let memoryGapSeconds = 1.5

    let leadInSeconds: TimeInterval
    let stopsReference: Bool
    let silenceSeconds: TimeInterval

    init(drill: SingDrill, outputIsHeadphones: Bool) {
        if drill == .fromMemory {
            leadInSeconds = Self.referenceSeconds
            stopsReference = true
            silenceSeconds = Self.memoryGapSeconds
        } else if outputIsHeadphones {
            leadInSeconds = Self.headphoneLeadInSeconds
            stopsReference = false
            silenceSeconds = 0
        } else {
            leadInSeconds = Self.referenceSeconds
            stopsReference = true
            silenceSeconds = Self.speakerTailSeconds
        }
    }
}
