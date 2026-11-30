public enum DroneSet: String, Codable, Sendable { case a, b }

public struct DroneState: Codable, Equatable, Sendable {
    public var key: PitchClass?
    public var set: DroneSet = .a
    public var layer2 = 0.0
    public var cutoff = 1.0
    public var shimmer = 0.0
    public var intervals = 0.0
    public var volume = 0.8
    public var lowCut = false
    public init(key: PitchClass? = nil) { self.key = key }
}

public struct Session: Codable, Equatable, Sendable {
    public var cursor: SetCursor
    /// Index 0 = knob 1.
    public var knobs: [Double]
    public var transpose: Int
    public var drone: DroneState
    public var locked: Bool
    public init(cursor: SetCursor, knobs: [Double], transpose: Int, drone: DroneState, locked: Bool) {
        self.cursor = cursor; self.knobs = knobs; self.transpose = transpose; self.drone = drone; self.locked = locked
    }
}
