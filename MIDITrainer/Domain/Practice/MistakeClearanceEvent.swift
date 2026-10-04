import Foundation

/// One step in a queued melody's clearance-ladder history. The event log is
/// append-only, so queue composition and every member's clearance at any past
/// instant can be reconstructed by folding events in order.
struct MistakeClearanceEvent: Equatable {
    enum Kind: String {
        case queued
        case pass
        case fail
        case removed
    }

    /// Nil for backfilled events whose queue row no longer exists.
    let mistakeId: Int64?
    let seed: UInt64
    let at: Date
    let kind: Kind
    /// The clearance rung after this event; nil for `removed`.
    let clearanceAfter: Int?
    let clearanceUnit: Int?
    let backfilled: Bool

    /// Identity of the queue member this event belongs to, stable across the
    /// backfilled/live boundary when the queue row id is known.
    var memberKey: String {
        mistakeId.map { "m\($0)" } ?? "s\(seed)"
    }
}
