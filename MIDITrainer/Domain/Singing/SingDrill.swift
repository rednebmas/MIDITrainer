import Foundation

/// Stored by raw value; older rows may hold retired drills ("held", "jumps", "fromMemory"),
/// which are never read back as a `SingDrill`.
nonisolated enum SingDrill: String, CaseIterable, Identifiable, Sendable {
    case random
    case scale
    case harmony

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .random: return "Random notes"
        case .scale: return "Scales"
        case .harmony: return "Harmony"
        }
    }
}

/// When the reference sounds relative to grading. Through a speaker the piano leaks into
/// the mic, so it must stop before listening starts: `scripts/sing_check/bleed.sh` showed a
/// sounding root pulls the tracker off the voice and lets an octave be "held" in silence.
/// Headphones keep it sounding, and a harmony root is re-struck as the sample decays.
nonisolated struct SingTrialPlan: Equatable {
    static let referenceSeconds = 1.5
    static let headphoneLeadInSeconds = 0.5
    static let speakerTailSeconds = 0.15
    static let harmonyRestrikeSeconds = 2.0

    let leadInSeconds: TimeInterval
    let stopsReference: Bool
    let silenceSeconds: TimeInterval
    let restrikeSeconds: TimeInterval?

    init(outputIsHeadphones: Bool, drill: SingDrill) {
        leadInSeconds = outputIsHeadphones ? Self.headphoneLeadInSeconds : Self.referenceSeconds
        stopsReference = !outputIsHeadphones
        silenceSeconds = outputIsHeadphones ? 0 : Self.speakerTailSeconds
        restrikeSeconds = outputIsHeadphones && drill == .harmony ? Self.harmonyRestrikeSeconds : nil
    }
}
