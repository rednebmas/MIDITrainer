import Foundation

/// Stored by raw value; older rows may hold retired drills ("held", "jumps", "fromMemory"),
/// which are never read back as a `SingDrill`.
nonisolated enum SingDrill: String, CaseIterable, Identifiable, Sendable {
    case random
    case scale

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .random: return "Random notes"
        case .scale: return "Scales"
        }
    }
}

/// When the reference sounds relative to grading. Through a speaker the piano leaks into
/// the mic, so it must stop before listening starts; headphones can keep it sounding.
nonisolated struct SingTrialPlan: Equatable {
    static let referenceSeconds = 1.5
    static let headphoneLeadInSeconds = 0.5
    static let speakerTailSeconds = 0.15

    let leadInSeconds: TimeInterval
    let stopsReference: Bool
    let silenceSeconds: TimeInterval

    init(outputIsHeadphones: Bool) {
        leadInSeconds = outputIsHeadphones ? Self.headphoneLeadInSeconds : Self.referenceSeconds
        stopsReference = !outputIsHeadphones
        silenceSeconds = outputIsHeadphones ? 0 : Self.speakerTailSeconds
    }
}
