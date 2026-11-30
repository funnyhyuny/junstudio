import Foundation

public enum SlotState: Sendable, Equatable { case awake, asleep }

/// Decides when an unused layer's plugin can be disconnected (spec 5.1.1):
/// not current, no held notes, and below -90 dBFS for 1 second.
public struct SleepPolicy: Sendable {
    public var thresholdDb: Float = -90
    public var hold: TimeInterval = 1.0
    private var quietSince: [Int: TimeInterval] = [:]

    public init() {}

    public mutating func evaluate(slot: Int, levelDb: Float, active: Bool, busy: Bool, now: TimeInterval) -> SlotState {
        if active || busy || levelDb >= thresholdDb {
            quietSince[slot] = nil
            return .awake
        }
        let since = quietSince[slot] ?? now
        quietSince[slot] = since
        return now - since >= hold ? .asleep : .awake
    }
}
